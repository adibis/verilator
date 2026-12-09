// -*- mode: C++; c-file-style: "cc-mode" -*-
//*************************************************************************
// DESCRIPTION: Verilator: SMT-LIB constraint solver back-end
//
// Code available from: https://verilator.org
//
//*************************************************************************
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of either the GNU Lesser General Public License Version 3
// or the Perl Artistic License Version 2.0.
// SPDX-FileCopyrightText: 2003-2026 Wilson Snyder
// SPDX-License-Identifier: LGPL-3.0-only OR Artistic-2.0
//
//*************************************************************************
// V3SolverSmt's Transformations:
//
// Implements V3SolverBackend for solvers driven through SMT-LIB2 text by the
// VlRandomizer runtime (include/verilated_random.h), e.g. z3 or cvc5.
//
// Each class with constraints:
//      * gets a VlRandomizer member ('constraint'), set up in new()
//      * each constraint block becomes a <name>_setup_constraint task, which
//        registers variables (write_var) and adds SMT-LIB expressions (hard,
//        soft) built by ConstraintExprVisitor; __Vsetup_constraints calls them
//        in priority order (deepest-nested global constraints first)
//      * randomize() clears, re-runs the setup and calls the solver; arrays
//        with constrained sizes take a two-phase solve (sizes, then elements)
// Each randomize() with {...} and std::randomize() with {...}:
//      * lowers its constraints into a local VlRandomizer, derived from the
//        class one for randomize() with {...}
//
// Runs within the V3Randomize pass, and uses the AstNode user fields it
// documents; those owned by this back-end are:
//  AstVar::user3()         -> bool. Handled in constraints (shared with front end)
//  AstClass::user3p()      -> AstVar*.  Constrained randomizer variable
//  AstConstraint::user2p() -> AstTask*. Pointer to constraint setup procedure
//  AstConstraint::user3p() -> AstTask*. Pointer to resize procedure
//  AstConstraintForeach::user3p() -> AstNodeStmt*. Dist bucket preamble stmts (foreach case)
//  AstVar::user4p()        -> AstVar*.  Size variable for constrained queues
//  AstConstraintExpr::user4() -> bool. Lowered from a 'dist'
//
//*************************************************************************

#include "V3PchAstNoMT.h"  // VL_MT_DISABLED_CODE_UNIT

#include "verilatedos.h"

#include "V3SolverSmt.h"

#include "V3Const.h"
#include "V3File.h"
#include "V3MemberMap.h"
#include "V3Randomize.h"
#include "V3Task.h"
#include "V3UniqueNames.h"

VL_DEFINE_DEBUG_FUNCTIONS;

//######################################################################
// Helpers shared by the lowering visitors

class SmtUtil final {
public:
    // Walk up the extends chain from classp to find the nearest ancestor (starting
    // with classp itself) that has its own persistent VlRandomizer generator
    // variable (stored in AstClass::user3p()). That is normally classp itself, or
    // otherwise the base-most class, since createRandomGenerator() only creates
    // one on a class that owns class-level constraints; a purely-derived class
    // with no constraints of its own has no user3p() and defers to its base.
    static AstVar* getRandomGenerator(AstClass* const classp) {
        if (classp->user3p()) return VN_AS(classp->user3p(), Var);
        if (classp->extendsp()) return getRandomGenerator(classp->extendsp()->classp());
        return nullptr;
    }

    // Create __Vsetup_constraints function if non existant inside memberMap,
    // if existant return one already present
    static AstTask* getCreateConstraintSetupFunc(AstClass* classp, VMemberMap& memberMap) {
        static const char* const name = "__Vsetup_constraints";
        AstTask* setupAllTaskp = VN_AS(memberMap.findMember(classp, name), Task);
        if (setupAllTaskp) return setupAllTaskp;
        setupAllTaskp = new AstTask{classp->fileline(), "__Vsetup_constraints"};
        setupAllTaskp->classMethod(true);
        setupAllTaskp->isVirtual(true);
        classp->addMembersp(setupAllTaskp);
        memberMap.insert(classp, setupAllTaskp);
        return setupAllTaskp;
    }

    // Solver variable name for a constrained dynamic or queue size.
    static std::string sizeVarName(const AstVar* const varp) {
        return "__V" + varp->name() + "_size";
    }

    // Reserved in SMT-LIB; no encoded identifier contains the prefix
    static std::string varName(const std::string& name) {
        return (name == "_" || name == "as") ? "~" + name : name;
    }

    // A solve-before item orders variables; it does not constrain container size.
    static bool isSolveBeforeItem(const AstNode* nodep) {
        while ((nodep = nodep->aboveLoopp())) {
            if (VN_IS(nodep, ConstraintBefore)) return true;
            if (VN_IS(nodep, ConstraintExpr)) return false;
        }
        return false;
    }

    // Look through unpacked array dimensions to the element type
    static AstNodeDType* arrayElementDTypep(AstNodeDType* dtypep) {
        dtypep = dtypep->skipRefp();
        while (dtypep->isNonPackedArray()) dtypep = dtypep->subDTypep()->skipRefp();
        return dtypep;
    }

    // Whether dtypep is, or contains anywhere through unpacked array/struct
    // nesting, a real value. A packed struct can't hold one (IEEE disallows
    // real as a packed-struct member), so it's never worth descending into.
    static bool dtypeContainsReal(AstNodeDType* dtypep) {
        dtypep = dtypep->skipRefp();
        if (AstNodeDType* const subp = dtypep->subDTypep()) return dtypeContainsReal(subp);
        if (const AstNodeUOrStructDType* const structp = VN_CAST(dtypep, NodeUOrStructDType)) {
            if (structp->packed()) return false;
            for (AstMemberDType* const memberp : structp->memberspList()) {
                if (dtypeContainsReal(memberp->subDTypep())) return true;
            }
            return false;
        }
        const AstBasicDType* const basicp = VN_CAST(dtypep, BasicDType);
        return basicp && basicp->isDouble();
    }
    // Whether a type is, or contains anywhere through array/struct nesting, an enum
    static bool dtypeContainsEnum(AstNodeDType* dtypep) {
        dtypep = dtypep->skipRefToEnump();
        if (VN_IS(dtypep, EnumDType)) return true;
        if (const AstNodeUOrStructDType* const structp = VN_CAST(dtypep, NodeUOrStructDType)) {
            for (AstMemberDType* const memberp : structp->memberspList()) {
                if (dtypeContainsEnum(memberp->subDTypep())) return true;
            }
            return false;
        }
        AstNodeDType* const subp = dtypep->subDTypep();
        return subp && dtypeContainsEnum(subp);
    }
    // Constraint items are lowered in place, so while lowered they are held in the declarations
    // of a temporary block. When lowered to statements, the block stands where these go.
    static AstBegin* newItemsHolderp(FileLine* fl, AstNode* itemsp) {
        AstBegin* const holderp = new AstBegin{fl, "[EditWrapper]", nullptr, false};
        holderp->addDeclsp(itemsp);
        return holderp;
    }
    // Replace 'holderp' with the statements the items it holds were lowered to
    static void replaceWithLowered(AstBegin* holderp) {
        if (AstNode* const stmtsp = holderp->declsp()) {
            holderp->addNextHere(VN_AS(stmtsp->unlinkFrBackWithNext(), NodeStmt));
        }
        VL_DO_DANGLING(holderp->unlinkFrBack()->deleteTree(), holderp);
    }
};

//######################################################################
// Whether an index is a value the constraint setup can evaluate before the solve, once for each
// element: pure, reading no random variable, and reading no member through a handle, which can
// be null where the constraint does not apply

class SolverStateIndexVisitor final : public VNVisitorConst {
    // STATE
    bool m_handleRead = false;  // Reads a member through a handle, or an override might
    std::unordered_set<const AstNodeFTask*> m_calleeps;  // Functions already visited

    // VISITORS
    void visit(AstMemberRef*) override { m_handleRead = true; }
    void visit(AstMethodCall*) override { m_handleRead = true; }
    void visit(AstNodeFTaskRef* nodep) override {
        if (nodep->taskp()->isVirtual()) m_handleRead = true;
        iterateChildrenConst(nodep);
        if (m_calleeps.emplace(nodep->taskp()).second) iterateConst(nodep->taskp());
    }
    void visit(AstNode* nodep) override { iterateChildrenConst(nodep); }

    // CONSTRUCTORS
    explicit SolverStateIndexVisitor(AstNodeExpr* nodep) { iterateConst(nodep); }

public:
    static bool isStateIndex(AstNodeExpr* nodep) {
        return !nodep->user1() && nodep->isPure() && !SolverStateIndexVisitor{nodep}.m_handleRead;
    }
};

//######################################################################
// What the terms of an array method 'with' read, from one walk, and whether the existing lowering
// gives their non-random variables the meaning of values

class SolverWithTermVisitor final : public VNVisitorConst {
    // TYPES
    struct Facts final {
        int64_t hi = -1;  // Largest value it can have when known, else -1
    };

    // STATE
    int64_t m_itemsHi = -1;  // Largest index of the iterated fixed array, else -1
    std::string m_indexName;  // Name of the index argument of the 'with'
    bool m_readsValues = true;  // Non-random variables can be read as values
    std::vector<const AstVar*> m_stateVarps;  // Non-random variables read
    Facts m_facts;  // Of the expressions just visited, for their parent
    bool m_arrayFrom = false;  // Visiting the array a select or method call reads from

    // METHODS
    Facts factsOf(AstNode* nodep, bool arrayFrom = false) {
        VL_RESTORER(m_facts);
        VL_RESTORER(m_arrayFrom);
        m_facts = Facts{};
        m_arrayFrom = arrayFrom;
        iterateAndNextConstNull(nodep);
        return m_facts;
    }
    void merge(const Facts& facts) { m_facts.hi = facts.hi; }
    void mergeVar(const AstVar* varp) {
        if (!varp->rand().isRandomizable()) m_stateVarps.push_back(varp);
        merge({});
    }

    // VISITORS
    // A nested 'with' whose index has the name of this one hides it
    void visit(AstWith* nodep) override {
        VL_RESTORER(m_itemsHi);
        if (nodep->indexArgRefp()->name() == m_indexName) m_itemsHi = -1;
        iterateChildrenConst(nodep);
    }
    void visit(AstConst*) override {}
    void visit(AstLambdaArgRef* nodep) override {
        merge({nodep->index() && nodep->name() == m_indexName ? m_itemsHi : -1});
    }
    // The storage index plus the low index is the declared index; a negative low index reads as a
    // value past every array, so a position computed from it keeps the existing path
    void visit(AstAdd* nodep) override {
        const Facts lhs = factsOf(nodep->lhsp());
        factsOf(nodep->rhsp());
        const AstConst* const constp = VN_CAST(nodep->rhsp(), Const);
        merge({lhs.hi >= 0 && constp ? lhs.hi + constp->toUInt() : -1});
    }
    void visit(AstNodeVarRef* nodep) override {
        mergeVar(nodep->varp());
        // The solver reads no current value of a whole array
        if (!nodep->user1() && !m_arrayFrom
            && VN_IS(nodep->dtypep()->skipRefp(), UnpackArrayDType)) {
            m_readsValues = false;
        }
    }
    void visit(AstMemberRef* nodep) override {
        factsOf(nodep->fromp());
        // Another handle can alias the randomized object
        if (!nodep->user1() && nodep->varp()->rand().isRandomizable()) m_readsValues = false;
        mergeVar(nodep->varp());
    }
    void visit(AstNodeSel* nodep) override {
        factsOf(nodep->fromp(), true);
        const Facts pos = factsOf(nodep->bitp());
        const AstUnpackArrayDType* const adtypep
            = VN_CAST(nodep->fromp()->dtypep()->skipRefp(), UnpackArrayDType);
        const bool inRange = !adtypep || VN_IS(nodep->bitp(), Const)
                             || (pos.hi >= 0 && pos.hi < adtypep->elementsConst());
        // The solver reads no current value at a random position, and a value read past the end
        // aliases into range
        if (!nodep->fromp()->user1() && (nodep->bitp()->user1() || !inRange)) {
            m_readsValues = false;
        }
        merge({});
    }
    void visit(AstSel* nodep) override {
        const Facts from = factsOf(nodep->fromp());
        const Facts pos = factsOf(nodep->lsbp());
        const AstConst* const lsbp = VN_CAST(nodep->lsbp(), Const);
        const bool inRange
            = lsbp || (pos.hi >= 0 && pos.hi + nodep->width() <= nodep->fromp()->width());
        if (!nodep->fromp()->user1() && (nodep->lsbp()->user1() || !inRange)) {
            m_readsValues = false;
        }
        // A truncation keeps a value that fits its width; a known value is an index of 32 bits
        const bool keeps
            = lsbp && lsbp->isZero() && from.hi >= 0 && from.hi < (int64_t{1} << nodep->width());
        merge({keeps ? from.hi : -1});
    }
    void visit(AstCMethodHard* nodep) override {
        factsOf(nodep->fromp(), true);
        factsOf(nodep->pinsp());
        iterateAndNextConstNull(nodep->withp());
        merge({});
    }
    void visit(AstNodeExpr* nodep) override {
        {
            VL_RESTORER(m_arrayFrom);
            m_arrayFrom = false;
            iterateChildrenConst(nodep);
        }
        merge({});
    }
    void visit(AstNode* nodep) override { iterateChildrenConst(nodep); }

public:
    // CONSTRUCTORS
    explicit SolverWithTermVisitor(const AstCMethodHard* methodp) {
        const AstNodeDType* const dtypep = methodp->fromp()->dtypep()->skipRefp();
        const AstUnpackArrayDType* const itemsDtp = VN_CAST(dtypep, UnpackArrayDType);
        const AstAssocArrayDType* const assocDtp = VN_CAST(dtypep, AssocArrayDType);
        // Keys are iterated as integers
        if (assocDtp && !assocDtp->keyDTypep()->skipRefp()->isIntegralOrPacked()) {
            m_readsValues = false;
        }
        if (itemsDtp) m_itemsHi = itemsDtp->elementsConst() - 1;
        m_indexName = methodp->withp()->indexArgRefp()->name();
        iterateConst(methodp->withp()->exprp());
    }
    bool readsValues() const { return m_readsValues; }
    const std::vector<const AstVar*>& stateVarps() const { return m_stateVarps; }
    static bool anyIn(const std::vector<const AstVar*>& varps,
                      const std::unordered_set<const AstVar*>& setp) {
        for (const AstVar* const varp : varps) {
            if (setp.count(varp)) return true;
        }
        return false;
    }
};

//######################################################################
// Non-random variables that the 'with' terms of constraints read as solver variables: those of
// terms not read as values, and of every term reading one of them

class SolverWithSolvedVisitor final : public VNVisitorConst {
    // STATE
    std::unordered_set<const AstVar*>& m_varps;  // Solver variables found
    bool m_inConstraint = false;  // In a constraint item
    std::vector<std::vector<const AstVar*>> m_valueTerms;  // Variables of terms read as values

    // VISITORS
    void visit(AstNodeConstraintItem* nodep) override {
        VL_RESTORER(m_inConstraint);
        m_inConstraint = true;
        iterateChildrenConst(nodep);
    }
    void visit(AstCMethodHard* nodep) override {
        if (m_inConstraint && nodep->withp()) {
            const SolverWithTermVisitor term{nodep};
            if (term.readsValues()) {
                m_valueTerms.push_back(term.stateVarps());
            } else {
                for (const AstVar* const varp : term.stateVarps()) m_varps.insert(varp);
            }
        }
        iterateChildrenConst(nodep);
    }
    void visit(AstNode* nodep) override { iterateChildrenConst(nodep); }

public:
    // CONSTRUCTORS
    SolverWithSolvedVisitor(AstNode* nodep, std::unordered_set<const AstVar*>& varps)
        : m_varps{varps} {
        iterateAndNextConstNull(nodep);
        bool changed = true;
        while (changed) {
            changed = false;
            for (auto it = m_valueTerms.begin(); it != m_valueTerms.end();) {
                if (SolverWithTermVisitor::anyIn(*it, m_varps)) {
                    m_varps.insert(it->begin(), it->end());
                    it = m_valueTerms.erase(it);
                    changed = true;
                } else {
                    ++it;
                }
            }
        }
    }
};

//######################################################################
// Marks expanded 'with' term nodes random: calls, nodes with random operands, random-index objects

class SolverWithMarkVisitor final : public VNVisitor {
    // STATE
    bool m_rand = false;  // An operand of the current node is random

    // VISITORS
    void visit(AstNodeFTaskRef* nodep) override {
        iterateChildren(nodep);
        nodep->user1(true);
        m_rand = true;
    }
    void visit(AstMemberRef* nodep) override {
        {
            VL_RESTORER(m_rand);
            iterateChildren(nodep);
        }
        if (VN_IS(nodep->fromp(), NodeSel) && nodep->fromp()->user1()) nodep->user1(true);
        m_rand |= nodep->user1();
    }
    void visit(AstNode* nodep) override {
        bool rand;
        {
            VL_RESTORER(m_rand);
            m_rand = false;
            iterateChildren(nodep);
            rand = m_rand;
        }
        if (rand) nodep->user1(true);
        m_rand |= nodep->user1();
    }

public:
    // CONSTRUCTORS
    explicit SolverWithMarkVisitor(AstNode* nodep) { iterate(nodep); }
};

//######################################################################
// Visitor that turns constraints into template strings for solvers

// Arrays whose size the constraints name, all and those the size retry keeps
struct SizeRefs final {
    VInsertionSet<AstVar*> named;
    VInsertionSet<AstVar*> kept;
    bool hardLeftOut = false;  // The retry would leave out a hard constraint
    bool softLeftOut = false;  // The retry would leave out a soft constraint
};
// What the size retry needs from the lowering of the constraints
struct SizeSolveInfo final {
    const std::unordered_map<const AstVar*, AstVar*>& sizeVarArrays;  // Array of each size
    std::unordered_set<const AstNode*>& sizeDomainps;  // Generated 'size >= 0' constraints
    SizeRefs refs;
};

class ConstraintExprVisitor final : public VNVisitor {
    // NODE STATE
    // AstVar::user3() -> bool. Handled in constraints
    // AstNodeExpr::user1()    -> bool. Depending on a randomized variable
    // AstMemberRef::user2p()  -> AstNodeModule*. Pointer to containing module
    // VNuser3InUse m_inuser3; (Allocated for use in RandomizeVisitor)

    const RandModeVars& m_modeVars;  // Design-wide rand_mode facts
    // Most exponent bits times result bits a power expands to, bounding its multipliers
    static constexpr int MAX_POW_PRODUCT_BITS = 64;

    AstClass* const m_classp;  // Class being processed
    AstBegin* const m_inlineInitBlockp;  // Block to add write_var calls to
                                         // (may be null, then new() is used)
    AstNodeFTask* const m_memberrefInitTaskp;  // Fallback for memberref write_var when
                                               // classp has no randomize() (inherited members)
    AstVar* const m_genp;  // VlRandomizer variable of the class
    AstVar* m_randModeVarp;  // Relevant randmode state variable
    bool m_wantSingle = false;  // Whether to merge constraint expressions with LOGAND
    VMemberMap& m_memberMap;  // Member names cached for fast lookup
    bool m_structSel = false;  // Marks when inside structSel
                               // (used to format "%s.%s" for struct arrays and nested structs)
    bool m_inSoft = false;  // Inside a soft constraint
    bool m_deferRandModeHoist = false;  // Wait for the complete struct member path
    bool m_inSoft = false;  // In a soft constraint, which a disable soft matches by its text
    bool m_inRandSel = false;  // Under a bit or part select at a position the solver decides
    std::set<std::string>& m_writtenVars;  // Track which variable paths have write_var generated
                                           // (shared across all constraints)
    // Ids of the variables soft constraints reference, numbered in first use order. Only looked
    // up: these variables stay in the tree while constraints are lowered
    std::unordered_map<const AstVar*, uint32_t>& m_softVarIds;
    std::set<uint32_t>* m_softIdsp = nullptr;  // Ids the current soft constraint references
    const std::unordered_set<const AstVar*>& m_sizedVarps;  // Arrays a size() constrains
    // Non-random variables 'with' terms read as solver variables
    const std::unordered_set<const AstVar*>& m_withSolvedVars;
    bool m_withMarksAll = false;  // Lowering a 'with' term whose every read is solved
    std::unordered_set<const AstVar*> m_reduceVarps;  // Loop variables of lowered reductions
    // Handles that the constraint being emitted reads through, if any is
    std::vector<AstNodeExpr*>* m_nullCheckFrompsp = nullptr;
    // The same for the fold of a top-level if, until m_foldTakerp takes them over
    std::vector<AstNodeExpr*> m_foldNullCheckFromps;
    std::set<std::string> m_inlineWrittenVars;  // Per-instance tracking for inline constraints
    VInsertionSet<AstVar*>* m_sizeConstrainedArraysp = nullptr;  // Arrays with size constraints
    bool m_hardItem = false;  // Hard item, not from a dist, without a random-position select
    SizeSolveInfo* m_sizeSolvep = nullptr;  // For the constraints of a class, the size retry's
    // Size-constrained arrays the constraint being lowered reads, from all a fold merges
    std::unordered_set<AstVar*> m_elemArrays;  // Whose elements it reads
    std::unordered_set<AstVar*> m_sizeArrays;  // Whose sizes it reads
    bool m_iterates = false;  // The constraint being lowered iterates over a sized array
    bool m_plainSelect = false;  // It reads a sized array other than through an iteration of it
    std::unordered_set<AstVar*> m_foreachArrays;  // Sized arrays the enclosing foreaches iterate
    AstNodeExpr* m_conditionp = nullptr;  // Condition under which current expression is defined
                                          // (nullptr == always defined)
    AstNodeExpr* m_elementsExistp = nullptr;  // Elements read by the current constraint exist
    // Condition, by its operand, under which the operand being converted is read
    struct PathGuard final {
        AstNodeExpr* condp;  // Converted condition, or unconverted when computable
        bool negate;  // The operand is read when the condition fails
        bool computable;  // Condition computed before solving
    };
    std::vector<PathGuard> m_pathGuards;  // Guards of the operand being converted
    AstNodeFTask* m_prepareConstrainedArraysp = nullptr;  // Grow arrays for indexed struct access
    // Arrays sized by an always-active class constraint
    const std::unordered_set<const AstVar*>* m_classSizedArraysp = nullptr;
    uint32_t* m_uniqueConstraintIdp = nullptr;  // Current ID of unique call
    V3UniqueNames& m_uniqueNames;  // Unique names of temporaries, and of blocks holding them
    std::unordered_set<std::string>
        m_rangeConstrainedEnums;  // Enums with a declared-values constraint
    // First expression found under an inside index
    AstNode* m_firstExpressionInsideIndexp = nullptr;
    AstBegin* m_foreachBodyp = nullptr;  // Holder of the body of the innermost constraint-foreach
    std::set<const AstVar*> m_foreachIdxVars;  // Index vars of all enclosing constraint-foreaches
    // Array variable and dimension that each index var of an enclosing constraint-foreach walks
    std::unordered_map<const AstVar*, std::pair<const AstVar*, int>> m_foreachDims;
    const AstVar* m_reduceItemVarp = nullptr;  // Loop var of a reduction reading only its items
    const AstVar* m_reduceArrayp = nullptr;  // Array of the reduction whose items are lowered
    const AstVar* m_reduceIdxp = nullptr;  // Loop variable of that reduction
    bool m_inSoft = false;  // In a soft constraint, which a disable soft matches by its text
    // Solver variables named by constraints folded into a single expression (m_wantSingle)
    // by a top-level if; empty except between that fold and m_foldTakerp taking them over
    std::set<std::string> m_constraintVars;
    // Constraint replacing the top-level if whose folded names m_constraintVars holds
    const AstConstraintExpr* m_foldTakerp = nullptr;
    // Where the variable references being lowered record their solver names. Set by
    // visit(AstConstraintExpr*), the only visit reaching a variable reference: the other
    // constraint items either move their expressions into one or never iterate them.
    std::set<std::string>* m_constraintVarsp = nullptr;
    bool m_constraintMatchByText = false;  // Current soft constraint is matched by text
    std::unordered_set<const AstNode*> m_positives;  // Expressions only ever needed to hold
    // Compares of the current soft constraint lowered whole, each with a copy to unroll
    std::vector<std::pair<AstSFormatF*, AstNodeBiop*>>* m_softWholesp = nullptr;
    static constexpr int SMT_INDEX_WIDTH = 32;  // Solver index width of dynamic arrays, queues

    class NestedAccessPath final {
        AstMemberRef* m_topNestedArrayMemberRefp
            = nullptr;  // Top node of nested array/member access
        AstSFormatF* m_nestedNameFormatTopp = nullptr;  // Top node of variable's name format
        AstSFormatF* m_nestedNameFormatp = nullptr;  // Last node of variable's name format
        AstNode** m_firstExpressionInsideIndexPointerp
            = nullptr;  // First expression with no name, used for "Multiple expressions inside
                        // indices of complex expression in constraint" error

        std::string m_smtName;  // string name for shouldWriteVar checking

    public:
        void addVarNamePart(AstSFormatF* const nodep, std::string&& name) {
            if (!m_nestedNameFormatp) {
                m_nestedNameFormatTopp = nodep;
                m_nestedNameFormatp = m_nestedNameFormatTopp;
            } else {
                m_nestedNameFormatp->prependExprsp(nodep);
            }
            m_nestedNameFormatp = nodep;

            m_smtName.insert(0, "." + name);
            // Some expressions have empty name which can cause some variables to have the same
            // name and only first one will be written
            if (name == "") {
                if (*m_firstExpressionInsideIndexPointerp) {
                    (*m_firstExpressionInsideIndexPointerp)
                        ->v3warn(
                            E_UNSUPPORTED,
                            "Unsupported: Multiple expressions inside indices of complex "
                            "expression in constraint\n"
                                << (*m_firstExpressionInsideIndexPointerp)->warnContextPrimary()
                                << nodep->warnOther() << "... Location of second expression\n"
                                << nodep->warnContextSecondary());
                }
                *m_firstExpressionInsideIndexPointerp = nodep;
            }
        }

        AstMemberRef* accessTree() { return m_topNestedArrayMemberRefp; }
        const std::string& smtName() { return m_smtName; }

        AstStmtExpr* makeWriteVarStmt(AstVar* varp, AstVar* genp) {
            AstCMethodHard* const methodp = new AstCMethodHard{
                varp->fileline(),
                new AstVarRef{varp->fileline(), VN_AS(genp->user2p(), NodeModule), genp,
                              VAccess::READWRITE},
                VCMethod::RANDOMIZER_WRITE_VAR};
            methodp->dtypeSetVoid();

            methodp->addPinsp(m_topNestedArrayMemberRefp);  // Variable

            const AstNodeDType* const dtypep = varp->dtypep();  // Width
            const size_t width = m_topNestedArrayMemberRefp->varp()->dtypep()->width();
            methodp->addPinsp(new AstConst{dtypep->fileline(), AstConst::Unsized64{}, width});

            methodp->addPinsp(m_nestedNameFormatTopp);  // Solver name
            m_nestedNameFormatp = nullptr;

            methodp->addPinsp(
                new AstConst{dtypep->fileline(), AstConst::Unsized64{}, 0});  // Dimension

            m_topNestedArrayMemberRefp = nullptr;
            return methodp->makeStmt();
        }

        AstNodeExpr* cloneName() { return m_nestedNameFormatTopp->cloneTree(false); }
        AstMemberRef* topMemberRefp() const { return m_topNestedArrayMemberRefp; }

        void error() {
            VL_DO_DANGLING(m_topNestedArrayMemberRefp->deleteTree(), m_topNestedArrayMemberRefp);
        }

        NestedAccessPath(AstMemberRef* topMemberRefp, AstNode** pointerToFirstExprp)
            : m_topNestedArrayMemberRefp{topMemberRefp}
            , m_firstExpressionInsideIndexPointerp{pointerToFirstExprp} {}
        ~NestedAccessPath() {
            if (m_nestedNameFormatp) {
                VL_DO_CLEAR(m_nestedNameFormatTopp->deleteTree(),
                            m_nestedNameFormatTopp = nullptr);
                m_nestedNameFormatp = nullptr;
            }
        }
    };
    NestedAccessPath* m_nestedAccessp = nullptr;  // Indicates state of nested access
    static constexpr int RAND_INDEX_ELEMENTS_MAX = 16;  // Largest array lowered as a choice

    // Emit enum range hard constraint for a single variable
    AstNodeExpr* createEnumConstraint(FileLine* const fl, const std::string& smtName,
                                      AstEnumDType* const enumDtp, AstVar* const genVarp) {
        AstNodeModule* const genModp = VN_AS(genVarp->user2p(), NodeModule);
        const int width = enumDtp->width();
        // A random value is two-state, so it can only equal the items without X or Z bits
        std::string items;
        for (AstEnumItem* const itemp : enumDtp->originalOrThisDTypep()->itemspList()) {
            const AstConst* const vconstp = VN_AS(itemp->valuep(), Const);
            if (vconstp->num().isFourState()) continue;
            items += " (= " + smtName + " (_ bv" + vconstp->num().toDecimalU() + " "
                     + std::to_string(width) + "))";
        }
        const std::string constraint
            = items.empty() ? "(__Vbv false)" : "(__Vbv (or" + items + "))";
        AstCMethodHard* const callp = new AstCMethodHard{
            fl, new AstVarRef{fl, genModp, genVarp, VAccess::READWRITE}, VCMethod::RANDOMIZER_HARD,
            new AstConst{fl, AstConst::String{}, constraint}};
        // hard() pin layout is asserted in EmitCFunc: the variable list is always pin 2
        callp->addPinsp(new AstCExpr{fl, AstCExpr::Pure{}, "{\"" + smtName + "\"}"});
        callp->dtypeSetVoid();
        return callp;
    };

    // Routes nested sub-objects with static rand vars when the outer class has none.
    AstVar* findStaticRandModeVarMember(AstClass* classp) const {
        while (true) {
            if (AstVar* const varp
                = VN_CAST(m_memberMap.findMember(classp, "__Vstaticrandmode"), Var)) {
                return varp;
            }
            AstClassExtends* const extendsp = classp->extendsp();
            if (!extendsp) return nullptr;
            classp = extendsp->classp();
        }
    }
    // Reference to the static rand_mode array of a static variable's own class, if any
    AstVarRef* newStaticRandModeRefp(const AstVar* varp) const {
        AstClass* const classp = VN_CAST(varp->user2p(), Class);
        AstVar* const modeVarp = varp->lifetime().isStatic() && classp
                                     ? findStaticRandModeVarMember(classp)
                                     : nullptr;
        if (!modeVarp) return nullptr;
        return new AstVarRef{varp->fileline(), VN_AS(modeVarp->user2p(), NodeModule), modeVarp,
                             VAccess::READ};
    }

    // True when the aggregate is reached through rand-qualified struct members only
    bool isRandQualifiedPath(const AstNodeExpr* nodep) {
        while (nodep) {
            if (const AstStructSel* const selp = VN_CAST(nodep, StructSel)) {
                if (VN_IS(selp->memberp()->parentp(), StructDType)
                    && !selp->memberp()->rand().isRandomizable()) {
                    return false;
                }
                nodep = selp->fromp();
            } else if (const AstArraySel* const selp = VN_CAST(nodep, ArraySel)) {
                nodep = selp->fromp();
            } else if (const AstDynArraySel* const selp = VN_CAST(nodep, DynArraySel)) {
                nodep = selp->fromp();
            } else if (const AstQueueSel* const selp = VN_CAST(nodep, QueueSel)) {
                nodep = selp->fromp();
            } else if (const AstCMethodHard* const methodp = VN_CAST(nodep, CMethodHard)) {
                nodep = methodp->fromp();
            } else {
                break;
            }
        }
        return true;
    }

    // IEEE 1800-2023 18.4: all rand members of a rand unpacked struct are solved
    // concurrently, so unreferenced rand members must still reach the solver.
    static void markStructConstrainedRandRecurse(AstNodeDType* const dtypep) {
        AstStructDType* const structp = VN_CAST(SmtUtil::arrayElementDTypep(dtypep), StructDType);
        if (!structp || structp->packed()) return;
        structp->markConstrainedRand(true);
        for (AstMemberDType* const memberp : structp->memberspList()) {
            // Non-rand members keep their value. TODO: randc members are solved as
            // plain rand (uniform); per-member cyclic state is not generated for structs.
            if (!memberp->rand().isRandomizable()) continue;
            memberp->markConstrainedRand(true);
            markStructConstrainedRandRecurse(memberp->subDTypep());
        }
    }

    // Build full path for a MemberRef chain (e.g., "obj.l2.l3.l4")
    std::string buildMemberPath(const AstMemberRef* const memberRefp) {
        const AstNode* fromp = memberRefp->fromp();
        if (const AstVarRef* const refp = VN_CAST(fromp, VarRef)) {
            // Base case: reached root VarRef
            return refp->name() + "." + memberRefp->name();
        } else if (const AstMemberRef* const fromRefp = VN_CAST(fromp, MemberRef)) {
            // Recursive case: build path from outer levels
            return buildMemberPath(fromRefp) + "." + memberRefp->name();
        }
        memberRefp->v3fatalSrc("Unexpected node type in MemberRef chain");
        return "";
    }
    // C++ initializer list of the recorded symbols
    static std::string constraintVarsList(const std::set<std::string>& vars) {
        std::string list = "{";
        for (const std::string& name : vars) {
            if (list.size() > 1) list += ", ";
            list += "\"" + name + "\"";
        }
        return list + "}";
    }
    // Id of a variable's declaration, which soft constraints record instead of its paths
    uint32_t softVarId(const AstVar* varp) {
        return m_softVarIds.emplace(varp, m_softVarIds.size() + 1).first->second;
    }

    static AstNodeExpr* getFromp(const AstNodeExpr* const nodep) {
        if (const AstDynArraySel* const selp = VN_CAST(nodep, DynArraySel)) return selp->fromp();
        if (const AstQueueSel* const selp = VN_CAST(nodep, QueueSel)) return selp->fromp();
        return getSelFromp(nodep);
    }
    // Element of a dynamic array or queue, counted from the front
    static bool isFrontElementSel(const AstNode* nodep) {
        if (const AstQueueSel* const selp = VN_CAST(nodep, QueueSel)) return !selp->fromBack();
        return VN_IS(nodep, DynArraySel);
    }
    static bool isSelOrMethod(const AstNode* nodep) {
        return VN_IS(nodep, StructSel) || VN_IS(nodep, DynArraySel) || VN_IS(nodep, QueueSel)
               || VN_IS(nodep, CMethodHard);
    }

    static std::string extractSolveBeforeBaseName(const AstNodeExpr* exprp) {
        while (const AstNodeExpr* const fromp = getFromp(exprp)) exprp = fromp;
        if (const AstVarRef* const vrefp = VN_CAST(exprp, VarRef)) return vrefp->name();
        return "";
    }

    // Solver name of the element at index 'idxp' of the array named 'namep'. The index is
    // formatted as 32 bits, so as 8 hex digits.
    static AstNodeExpr* newElementNamep(FileLine* fl, AstNodeExpr* namep, AstNodeExpr* idxp) {
        AstNodeExpr* const idx32p
            = adjustWidth(fl, idxp->cloneTreePure(false), 32, VSigning::UNSIGNED);
        AstSFormatF* const hexp = new AstSFormatF{fl, "%x", false, idx32p};
        AstNodeExpr* const prefixp
            = new AstConcatN{fl, namep, new AstConst{fl, AstConst::String{}, "."}};
        return new AstConcatN{fl, prefixp, hexp};
    }

    // Solver name of the variable referenced by the selects and array elements in 'nodep'
    static AstNodeExpr* buildNamePrefix(FileLine* fl, const AstNodeExpr* const nodep) {
        if (const AstVarRef* const refp = VN_CAST(nodep, VarRef)) {
            return new AstConst{fl, AstConst::String{}, refp->name()};
        }

        // Empty if not rooted in a variable, as under an unsupported MemberRef reported below
        const AstNodeExpr* const fromp = getFromp(nodep);
        AstNodeExpr* const namep
            = fromp ? buildNamePrefix(fl, fromp) : new AstConst{fl, AstConst::String{}, ""};

        if (const AstStructSel* const selp = VN_CAST(nodep, StructSel)) {
            return new AstConcatN{fl, namep,
                                  new AstConst{fl, AstConst::String{}, "." + selp->name()}};
        } else if (VN_IS(nodep, MemberRef)) {
            nodep->v3warn(E_UNSUPPORTED,
                          "Unsupported: Nested array element access in global constraint");
        } else if (const AstDynArraySel* const selp = VN_CAST(nodep, DynArraySel)) {
            return newElementNamep(fl, namep, selp->bitp());
        } else if (const AstQueueSel* const selp = VN_CAST(nodep, QueueSel)) {
            UASSERT_OBJ(!selp->fromBack(), selp, "Unexpected queue select from back");
            return newElementNamep(fl, namep, selp->bitp());
        } else if (VN_IS(nodep, CMethodHard)) {
            nodep->v3fatalSrc("Unexpected CMethodHard: " << nodep->prettyTypeNameQ());
        }
        return namep;
    }

    // Solver name of a solve-before variable reference, as a string expression.
    // Handles simple vars, struct selects, and array element selects (for foreach).
    static AstNodeExpr* buildPathExpr(FileLine* const fl, const AstNodeExpr* nodep,
                                      const std::string selName) {
        AstNodeExpr* const namep = buildNamePrefix(fl, nodep);
        if (selName.empty()) return namep;
        return new AstConcatN{fl, namep, new AstConst{fl, AstConst::String{}, "." + selName}};
    }

    // Helper: get fromp from MemberRef or StructSel
    static AstNodeExpr* getSelFromp(const AstNodeExpr* exprp) {
        if (const AstMemberRef* const memberRefp = VN_CAST(exprp, MemberRef))
            return memberRefp->fromp();
        if (const AstStructSel* const sp = VN_CAST(exprp, StructSel)) return sp->fromp();
        return nullptr;
    }

    // Solver name of a solve-before variable reference, as a string expression.
    // Returns nullptr for unsupported expression types.
    AstNodeExpr* buildSolveBeforeNameExpr(FileLine* fl, AstNodeExpr* exprp) {
        if (const AstVarRef* const varrefp = VN_CAST(exprp, VarRef)) {
            return new AstConst{fl, AstConst::String{}, SmtUtil::varName(varrefp->name())};
        }
        // Handle MemberRef or StructSel (V3Width converts MemberRef -> StructSel for structs)
        if (AstNodeExpr* const selFromp = getSelFromp(exprp)) {
            const std::string selName = exprp->name();
            // Check if fromp chain contains ArraySel (e.g., cfg[i].w)
            if (const AstArraySel* const arrSelp = VN_CAST(selFromp, ArraySel)) {
                std::string baseName;
                if (const AstVarRef* const vp = VN_CAST(arrSelp->fromp(), VarRef)) {
                    baseName = vp->name();
                } else if (const AstMemberRef* const memberRefp
                           = VN_CAST(arrSelp->fromp(), MemberRef)) {
                    baseName = buildMemberPath(memberRefp);
                }
                if (baseName.empty()) return nullptr;
                return newElementNamep(fl, new AstConst{fl, AstConst::String{}, baseName},
                                       arrSelp->bitp());
            }
            // Static member path (obj.field)
            if (const AstVarRef* const vp = VN_CAST(selFromp, VarRef)) {
                return new AstConst{fl, AstConst::String{}, vp->name() + "." + selName};
            }
            if (VN_IS(selFromp, MemberRef) || VN_IS(selFromp, StructSel)
                || VN_IS(selFromp, DynArraySel) || VN_IS(selFromp, QueueSel)) {
                return buildPathExpr(fl, selFromp, selName);
            }
            return nullptr;
        }
        if (const AstCMethodHard* const methodp = VN_CAST(exprp, CMethodHard)) {
            if (methodp->method() == VCMethod::DYN_SIZE) {
                const AstVar* varp = nullptr;
                if (const AstVarRef* const varrefp = VN_CAST(methodp->fromp(), VarRef)) {
                    varp = varrefp->varp();
                } else if (const AstMemberRef* const memberp
                           = VN_CAST(methodp->fromp(), MemberRef)) {
                    const std::string path = buildMemberPath(memberp);
                    return new AstConst{fl, AstConst::String{},
                                        path.substr(0, path.size() - memberp->name().size())
                                            + SmtUtil::sizeVarName(memberp->varp())};
                }
                if (varp) {
                    // The size may be introduced later by an inline constraint; the solver
                    // ignores the edge when no size variable is registered.
                    return new AstConst{fl, AstConst::String{}, SmtUtil::sizeVarName(varp)};
                }
            }
        }
        if (VN_IS(exprp, DynArraySel) || VN_IS(exprp, QueueSel)) {
            return buildPathExpr(fl, exprp, "");
        }
        const AstNodeSel* selp = VN_CAST(exprp, ArraySel);
        if (!selp) selp = VN_CAST(exprp, AssocSel);
        if (selp) {
            // arr[i] -> dynamic name
            std::string baseName;
            if (const AstVarRef* const vp = VN_CAST(selp->fromp(), VarRef)) {
                baseName = vp->name();
            } else if (const AstMemberRef* const memberRefp = VN_CAST(selp->fromp(), MemberRef)) {
                baseName = buildMemberPath(memberRefp);
            }
            if (baseName.empty()) return nullptr;
            return newElementNamep(fl, new AstConst{fl, AstConst::String{}, baseName},
                                   selp->bitp());
        }
        // Packed struct member: SEL(ARRAYSEL(...)) -- bit select on array element.
        // Solver registers the whole element, so promote to array element level.
        if (const AstSel* const bitSelp = VN_CAST(exprp, Sel)) {
            return buildSolveBeforeNameExpr(fl, bitSelp->fromp());
        }
        return nullptr;
    }

    AstSFormatF* getConstFormat(AstNodeExpr* nodep) {
        return new AstSFormatF{nodep->fileline(), (nodep->width() & 3) ? "#b%b" : "#x%x", false,
                               nodep};
    }
    // Replace a select the solver reads with its value when the program runs. Under a member
    // select the select reads the solver, so that value is not known, which emit reports.
    void editRuntimeFormat(AstNodeExpr* nodep) {
        VNRelinker handle;
        nodep->unlinkFrBack(&handle);
        AstSFormatF* const formatp = getConstFormat(nodep);
        formatp->solverIndex(m_structSel);
        handle.relink(formatp);
    }
    bool editFormat(AstNodeExpr* nodep) {
        if (nodep->user1()) return false;
        // Replace computable expression with SMT constant
        VNRelinker handle;
        nodep->unlinkFrBack(&handle);
        handle.relink(getConstFormat(nodep));
        return true;
    }
    AstNodeExpr* wrapWithCond(AstNodeExpr* const exprp, AstNodeExpr* const condp,
                              const int width) {
        if (condp) {
            FileLine* const flp = exprp->fileline();
            return new AstCond{
                flp, condp, exprp,
                getConstFormat(new AstConst{flp, AstConst::WidthedValue{}, width, 0})};
        }
        return exprp;
    }
    // Converted constraint that holds only when the elements it reads exist
    AstNodeExpr* newExistsAndp(AstNodeExpr* const existp, AstNodeExpr* const constraintp) {
        AstLogAnd* const andp = new AstLogAnd{constraintp->fileline(), existp, constraintp};
        andp->user1(true);
        return VN_AS(iterateSubtreeReturnEdits(andp), NodeExpr);
    }
    // Condition under which the operand being converted is read
    AstNodeExpr* newPathCondp() {
        AstNodeExpr* pathp = nullptr;
        for (const PathGuard& guard : m_pathGuards) {
            FileLine* const fl = guard.condp->fileline();
            AstNodeExpr* termp = guard.condp->cloneTreePure(false);
            if (guard.computable) termp = getConstFormat(termp);
            if (guard.negate) {
                termp = new AstLogNot{fl, termp};
                termp->user1(true);
            }
            if (pathp) {
                pathp = new AstLogAnd{fl, pathp, termp};
                pathp->user1(true);
            } else {
                pathp = termp;
            }
        }
        return pathp;
    }
    AstSFormatF* editSMT(AstNodeExpr* nodep, AstNodeExpr* lhsp = nullptr,
                         AstNodeExpr* rhsp = nullptr, AstNodeExpr* thsp = nullptr,
                         const std::string& smtText = "") {
        // Replace incomputable (result-dependent) expression with SMT expression
        std::string smtExpr = nodep->emitSMT();  // Might need child width (AstExtend)
        if (!smtText.empty()) smtExpr = smtText;
        if (smtExpr == "") {
            nodep->v3warn(E_UNSUPPORTED, "Unsupported expression inside constraint");
            return nullptr;
        }

        const int lhsWidth = lhsp ? lhsp->width() : 0;
        const int rhsWidth = rhsp ? rhsp->width() : 0;
        const int thsWidth = thsp ? thsp->width() : 0;
        AstNodeExpr* lhsCondp = nullptr;
        AstNodeExpr* rhsCondp = nullptr;
        AstNodeExpr* thsCondp = nullptr;

        if (lhsp) {
            VL_RESTORER(m_conditionp);
            m_conditionp = nullptr;
            lhsp = VN_AS(iterateSubtreeReturnEdits(lhsp->backp() ? lhsp->unlinkFrBack() : lhsp),
                         NodeExpr);
            lhsCondp = m_conditionp;
        }
        // The later operands of a short-circuit operator or of ?: are read only under the first
        const bool guarded = VN_IS(nodep, LogAnd) || VN_IS(nodep, LogOr) || VN_IS(nodep, LogIf)
                             || VN_IS(nodep, Cond);
        if (rhsp) {
            VL_RESTORER(m_conditionp);
            m_conditionp = nullptr;
            if (guarded) m_pathGuards.push_back({lhsp, VN_IS(nodep, LogOr), false});
            rhsp = VN_AS(iterateSubtreeReturnEdits(rhsp->backp() ? rhsp->unlinkFrBack() : rhsp),
                         NodeExpr);
            if (guarded) m_pathGuards.pop_back();
            rhsCondp = m_conditionp;
        }
        if (thsp) {
            VL_RESTORER(m_conditionp);
            m_conditionp = nullptr;
            if (guarded) m_pathGuards.push_back({lhsp, true, false});
            thsp = VN_AS(iterateSubtreeReturnEdits(thsp->backp() ? thsp->unlinkFrBack() : thsp),
                         NodeExpr);
            if (guarded) m_pathGuards.pop_back();
            thsCondp = m_conditionp;
        }

        AstNodeExpr* argsp = nullptr;
        for (string::iterator pos = smtExpr.begin(); pos != smtExpr.end(); ++pos) {
            if (pos[0] == '%') {
                ++pos;
                switch (pos[0]) {
                case '%': break;
                case 'l':
                    pos[0] = 's';
                    UASSERT_OBJ(lhsp, nodep, "emitSMT() references undef node");
                    argsp = AstNode::addNext(argsp, wrapWithCond(lhsp, lhsCondp, lhsWidth));
                    lhsp = nullptr;
                    break;
                case 'r':
                    pos[0] = 's';
                    UASSERT_OBJ(rhsp, nodep, "emitSMT() references undef node");
                    argsp = AstNode::addNext(argsp, wrapWithCond(rhsp, rhsCondp, rhsWidth));
                    rhsp = nullptr;
                    break;
                case 't':
                    pos[0] = 's';
                    UASSERT_OBJ(thsp, nodep, "emitSMT() references undef node");
                    argsp = AstNode::addNext(argsp, wrapWithCond(thsp, thsCondp, thsWidth));
                    thsp = nullptr;
                    break;
                default: nodep->v3fatalSrc("Unknown emitSMT format code: %" << pos[0]); break;
                }
            }
        }
        UASSERT_OBJ(!lhsp, nodep, "Missing emitSMT %l for " << lhsp);
        UASSERT_OBJ(!rhsp, nodep, "Missing emitSMT %r for " << rhsp);
        UASSERT_OBJ(!thsp, nodep, "Missing emitSMT %t for " << thsp);
        AstSFormatF* const newp = new AstSFormatF{nodep->fileline(), smtExpr, false, argsp};

        nodep->replaceWith(newp);
        VL_DO_DANGLING(pushDeletep(nodep), nodep);
        return newp;
    }

    AstNodeExpr* editSingle(FileLine* fl, AstNode* itemsp) {
        if (!itemsp) return nullptr;

        VL_RESTORER(m_wantSingle);
        m_wantSingle = true;

        {
            AstBegin* const tempp = SmtUtil::newItemsHolderp(fl, itemsp->unlinkFrBackWithNext());
            VL_DO_DANGLING(iterateAndNextNull(tempp->declsp()), itemsp);
            itemsp = tempp->declsp();
            if (itemsp) itemsp->unlinkFrBackWithNext();
            VL_DO_DANGLING(tempp->deleteTree(), tempp);
        }
        if (!itemsp) return nullptr;

        AstNodeExpr* const exprsp = VN_CAST(itemsp, NodeExpr);
        UASSERT_OBJ(exprsp, itemsp, "Single not expression?");

        if (!exprsp->nextp()) return exprsp;

        std::ostringstream fmt;
        fmt << "(bvand";
        for (AstNode* itemp = exprsp; itemp; itemp = itemp->nextp()) fmt << " %s";
        fmt << ')';
        return new AstSFormatF{fl, fmt.str(), false, exprsp};
    }

    static AstNodeExpr* newSel(FileLine* fl, AstNodeExpr* arrayp, AstNodeExpr* idxp) {
        // similar to V3WidthSel.cpp
        // skipRefp() unwraps typedef wrappers (AstRefDType) so the dtype kind
        // checks below recognize types spelled as `typedef <scalar> <name>[$]`.
        AstNodeDType* const arrDtp = arrayp->dtypep()->skipRefp();
        AstNodeExpr* selp = nullptr;
        if (VN_IS(arrDtp, DynArrayDType))
            selp = new AstDynArraySel{fl, arrayp, idxp};
        else if (VN_IS(arrDtp, QueueDType))
            selp = new AstQueueSel{fl, arrayp, idxp};
        else if (VN_IS(arrDtp, UnpackArrayDType))
            selp = new AstArraySel{fl, arrayp, idxp};
        else if (VN_IS(arrDtp, AssocArrayDType))
            selp = new AstAssocSel{fl, arrayp, idxp};
        else if (VN_IS(arrDtp, WildcardArrayDType))
            selp = new AstWildcardSel{fl, arrayp, idxp};
        UASSERT_OBJ(selp, arrayp, "Selecting from non-array?");
        return selp;
    }

    // Width of an index selecting from the array, which sets the digits of element names
    static int selectIndexWidth(const AstUnpackArrayDType* dtypep) {
        return V3Number::log2b(dtypep->hi() - std::min(dtypep->lo(), 0)) + 1;
    }
    // Convert expression to target width using extend or truncate as needed
    static AstNodeExpr* adjustWidth(FileLine* fl, AstNodeExpr* exprp, int targetWidth,
                                    VSigning targetSigning) {
        const int exprWidth = exprp->width();
        if (targetWidth > exprWidth) {
            // Extend to match target width
            AstNodeExpr* const resultp = new AstExtend{fl, exprp, targetWidth};
            resultp->dtypeChgSigned(targetSigning);
            return resultp;
        } else if (targetWidth < exprWidth) {
            // Truncate to match target width
            AstNodeExpr* const resultp = new AstSel{fl, exprp, 0, targetWidth};
            resultp->dtypeChgSigned(targetSigning);
            return resultp;
        } else {
            // Width already matches
            return exprp;
        }
    }

    // Extract return expression from a simple function body, or nullptr if too complex.
    // Uses foreach to walk all assigns regardless of body organization (JumpBlock nesting etc.).
    // Takes the last assignment to the return variable -- the first is the initializer.
    AstNodeExpr* extractReturnExpr(AstFunc* funcp) {
        AstVar* const retVarp = funcp->fvarp();
        if (!retVarp) return nullptr;
        AstNodeExpr* retExprp = nullptr;
        int assignCount = 0;
        funcp->foreach([&](AstAssign* assignp) {
            AstVarRef* const lhsp = VN_CAST(assignp->lhsp(), VarRef);
            if (!lhsp || lhsp->varp() != retVarp) return;
            retExprp = assignp->rhsp();
            ++assignCount;
        });
        // Simple function: initializer + return (2) or just return (1)
        if (assignCount > 2 || !retExprp) return nullptr;
        return retExprp;
    }

    // Bottom-up user1 propagation on inlined expression tree
    void propagateUser1InlineRecurse(AstNodeExpr* nodep) {
        if (VN_IS(nodep, NodeVarRef)) {
            nodep->user1(VN_AS(nodep, NodeVarRef)->varp()->rand().isRandomizable());
            return;
        }
        if (VN_IS(nodep, Const)) {
            nodep->user1(false);
            return;
        }
        int anyChild = false;  // Used as bool
        if (AstNodeExpr* const cp = VN_CAST(nodep->op1p(), NodeExpr)) {
            propagateUser1InlineRecurse(cp);
            anyChild |= cp->user1();
        }
        if (AstNodeExpr* const cp = VN_CAST(nodep->op2p(), NodeExpr)) {
            propagateUser1InlineRecurse(cp);
            anyChild |= cp->user1();
        }
        if (AstNodeExpr* const cp = VN_CAST(nodep->op3p(), NodeExpr)) {
            propagateUser1InlineRecurse(cp);
            anyChild |= cp->user1();
        }
        if (AstNodeExpr* const cp = VN_CAST(nodep->op4p(), NodeExpr)) {
            propagateUser1InlineRecurse(cp);
            anyChild |= cp->user1();
        }
        nodep->user1(anyChild);
    }

    // Prepend the bucket preamble stmts stored on user3p by lowerDistConstraints to the
    // statements that will become the body of the generated AstForeach, so the per-element
    // bucket draw is evaluated in the same scope as its references.
    static AstNodeStmt* prependDistPreamble(AstConstraintForeach* nodep, AstNodeStmt* bodyp) {
        AstNodeStmt* const preamblep = VN_AS(nodep->user3p(), NodeStmt);
        if (!preamblep) return bodyp;
        nodep->user3p(nullptr);
        preamblep->addNext(bodyp);
        return preamblep;
    }

    // Constraint text over the elements of an array is built at run time, by a loop
    // appending to a string variable.

    // Variable the text is built in
    static AstVar* newTextVarp(AstNode* nodep) {
        AstVar* const varp = new AstVar{nodep->fileline(), VVarType::BLOCKTEMP, "__Vtext",
                                        nodep->findStringDType()};
        varp->lifetime(VLifetime::AUTOMATIC_EXPLICIT);
        return varp;
    }
    // Statement appending 'exprp' to the text in 'varp'
    static AstStmtExpr* newTextAppendp(FileLine* flp, AstVar* varp, AstNodeExpr* exprp) {
        AstCFuncHard* const callp = new AstCFuncHard{flp, VCFunction::STRING_APPEND,
                                                     new AstVarRef{flp, varp, VAccess::READWRITE}};
        callp->addPinsp(exprp);
        callp->dtypeSetVoid();
        return callp->makeStmt();
    }
    // Statement appending a space and the term 'termp' to the text in 'varp'
    static AstStmtExpr* newTermAppendp(FileLine* flp, AstVar* varp, AstNodeExpr* termp) {
        return newTextAppendp(
            flp, varp, new AstConcatN{flp, new AstConst{flp, AstConst::String{}, " "}, termp});
    }
    // The SMT operator 'op' applied to the terms in 'varp', or 'identity' if there are none
    static AstCond* newTextApplyp(FileLine* flp, AstVar* varp, const std::string& op,
                                  const std::string& identity) {
        AstNodeExpr* const isEmptyp = new AstEqN{flp, new AstVarRef{flp, varp, VAccess::READ},
                                                 new AstConst{flp, AstConst::String{}, ""}};
        AstNodeExpr* const openp
            = new AstConcatN{flp, new AstConst{flp, AstConst::String{}, "(" + op},
                             new AstVarRef{flp, varp, VAccess::READ}};
        AstNodeExpr* const appliedp
            = new AstConcatN{flp, openp, new AstConst{flp, AstConst::String{}, ")"}};
        return new AstCond{flp, isEmptyp, new AstConst{flp, AstConst::String{}, identity},
                           appliedp};
    }
    // The text 'resultp', after 'foreachp' built it in 'varp', starting from 'init'
    AstSFormatF* newTextBuildp(FileLine* flp, AstVar* varp, const std::string& init,
                               AstForeach* foreachp, AstNodeExpr* resultp) {
        AstBegin* const blockp
            = new AstBegin{flp, m_uniqueNames.get("__VrandBlock"), nullptr, true};
        blockp->addDeclsp(varp);
        blockp->addStmtsp(new AstAssign{flp, new AstVarRef{flp, varp, VAccess::WRITE},
                                        new AstConst{flp, AstConst::String{}, init}});
        blockp->addStmtsp(foreachp);
        return new AstSFormatF{flp, "%s", false, new AstExprStmt{flp, blockp, resultp}};
    }

    // True if the statement references an index variable of an enclosing
    // constraint-foreach. Such a statement must stay inside the loop body; hoisting
    // it out leaves a dangling reference once task inlining deletes the index.
    bool referencesForeachIdx(const AstNode* nodep) const {
        if (m_foreachIdxVars.empty()) return false;
        return nodep->exists(
            [&](const AstVarRef* refp) { return m_foreachIdxVars.count(refp->varp()) != 0; });
    }

    AstBegin* newInitBlockp(AstNodeFTask* const taskp) const {
        AstBegin* const blockp = new AstBegin{
            taskp->fileline(), m_uniqueNames.get("__Vconstraint_init"), nullptr, true};
        taskp->addStmtsp(blockp);
        return blockp;
    }

    // Branch to the given block, taken only when every handle of the member reference chain is set
    static AstIf* newNonNullIfp(const AstMemberRef* memberRefp, AstBegin* thenp) {
        FileLine* const fl = memberRefp->fileline();
        AstNodeExpr* condp = nullptr;
        while (memberRefp) {
            AstNodeExpr* const neqp = new AstNeq{fl, memberRefp->fromp()->cloneTreePure(false),
                                                 new AstConst{fl, AstConst::Null{}}};
            condp = condp ? new AstLogAnd{fl, neqp, condp} : neqp;
            memberRefp = VN_CAST(memberRefp->fromp(), MemberRef);
        }
        return new AstIf{fl, condp, thenp};
    }

    // Drop the solver variable bound by an earlier call while its object is absent
    void addRemoveVar(AstIf* const ifp, AstVar* const varp, const std::string& smtName) {
        FileLine* const fl = varp->fileline();
        AstNodeExpr* const namep = m_nestedAccessp ? m_nestedAccessp->cloneName()
                                                   : new AstSFormatF{fl, smtName, false, nullptr};
        if (m_foreachBodyp && referencesForeachIdx(namep)) {
            VL_DO_DANGLING(namep->deleteTree(), namep);
            return;
        }
        AstCMethodHard* const removep = new AstCMethodHard{
            fl, new AstVarRef{fl, VN_AS(m_genp->user2p(), NodeModule), m_genp, VAccess::READWRITE},
            VCMethod::RANDOMIZER_REMOVE_VAR, namep};
        removep->dtypeSetVoid();
        ifp->addElsesp(removep->makeStmt());
    }

    // Place a solver-registration statement: into the enclosing foreach body when it
    // references an enclosing foreach index (so it is not hoisted out of the index's
    // scope), otherwise into the init block.
    void addRegistrationStmt(AstNodeStmt* const stmtp, AstBegin* const initp) {
        if (m_foreachBodyp && referencesForeachIdx(stmtp)) {
            // Appending to the body mid-iteration is safe: visit(AstNodeStmt) is a
            // no-op so the appended node is not re-processed, and prependDistPreamble()
            // correctly keeps it as a loop-body statement.
            m_foreachBodyp->addDeclsp(stmtp);
        } else {
            initp->addStmtsp(stmtp);
        }
    }

    // Create SFormatF for array dereference inside solver
    AstSFormatF* createSolverArrDerefp(FileLine* const fl, AstNodeExpr* const arrExprp,
                                       AstNodeExpr* const idxExprp) {
        AstNodeExpr* const argsp = AstNode::addNext(arrExprp, idxExprp);
        AstSFormatF* const formatp = new AstSFormatF{fl, "(select %s %s)", false, argsp};
        return formatp;
    }

    // Read-only copy of the variable argument of a registration
    static AstNodeExpr* newReadCopyp(AstNodeExpr* const refp) {
        AstNodeExpr* const copyp = refp->cloneTreePure(false);
        if (AstNodeVarRef* const varRefp = VN_CAST(copyp, NodeVarRef)) {
            varRefp->access(VAccess::READ);
        } else {
            VN_AS(copyp, MemberRef)->access(VAccess::READ);
        }
        return copyp;
    }

    void setRandMode(AstVar* const varp, AstMemberRef* const memberRefp,
                     AstNodeExpr* const registeredp, const std::string& smtName,
                     const RandomizeMode& randMode, AstBegin* const initp) {
        // A static's rand_mode is held by its class, a member's by its object
        AstNodeExpr* randModeArrayp = newStaticRandModeRefp(varp);
        if (!randModeArrayp) {
            UASSERT_OBJ(!varp->lifetime().isStatic(), varp, "No static rand_mode array");
            AstNodeModule* const varClassp = VN_AS(varp->user2p(), NodeModule);
            if (AstVar* const subRandModeVarp = RandModeVars::randModeVarp(varClassp)) {
                AstNodeExpr* const parentAccessp = memberRefp->fromp()->cloneTree(false);
                AstMemberRef* const randModeRefp
                    = new AstMemberRef{varp->fileline(), parentAccessp, subRandModeVarp};
                randModeRefp->dtypep(subRandModeVarp->dtypep());
                randModeArrayp = randModeRefp;
            }
        }
        if (randModeArrayp) {
            AstDynArraySel* const atp = new AstDynArraySel{
                varp->fileline(), randModeArrayp, new AstConst{varp->fileline(), randMode.index}};
            atp->dtypeSetUInt32();
            // rand_mode ON: clear disabled state
            AstCMethodHard* const enablep = new AstCMethodHard{
                varp->fileline(),
                new AstVarRef{varp->fileline(), VN_AS(m_genp->user2p(), NodeModule), m_genp,
                              VAccess::READWRITE},
                VCMethod::RANDOMIZER_CLEAR_VAR_DISABLED};
            enablep->dtypeSetVoid();
            AstNodeExpr* const nameExprp
                = m_nestedAccessp ? m_nestedAccessp->cloneName()
                                  : new AstSFormatF{varp->fileline(), smtName, false, nullptr};
            enablep->addPinsp(nameExprp);
            enablep->addPinsp(newReadCopyp(registeredp));
            // rand_mode OFF: set disabled state
            AstCMethodHard* const disablep = new AstCMethodHard{
                varp->fileline(),
                new AstVarRef{varp->fileline(), VN_AS(m_genp->user2p(), NodeModule), m_genp,
                              VAccess::READWRITE},
                VCMethod::RANDOMIZER_SET_VAR_DISABLED};
            disablep->dtypeSetVoid();
            AstNodeExpr* const disnp = nameExprp->cloneTree(false);
            disablep->addPinsp(disnp);
            disablep->addPinsp(newReadCopyp(registeredp));
            AstIf* const ifp
                = new AstIf{varp->fileline(), atp, enablep->makeStmt(), disablep->makeStmt()};
            addRegistrationStmt(ifp, initp);
        }
    }

    void markRandc(AstVar* const varp, const std::string& smtName, AstBegin* const initp) {
        AstCMethodHard* const markp = new AstCMethodHard{
            varp->fileline(),
            new AstVarRef{varp->fileline(), VN_AS(m_genp->user2p(), NodeModule), m_genp,
                          VAccess::READWRITE},
            VCMethod::RANDOMIZER_MARK_RANDC};
        markp->dtypeSetVoid();
        AstNodeExpr* const nameExprp
            = m_nestedAccessp ? m_nestedAccessp->cloneName()
                              : new AstSFormatF{varp->fileline(), smtName, false, nullptr};
        nameExprp->dtypep(varp->dtypep());
        markp->addPinsp(nameExprp);
        addRegistrationStmt(markp->makeStmt(), initp);
    }

    AstNodeModule* getLeftmostVarModulep(AstMemberRef* const memberRefp,
                                         AstVar* const varp) const {
        if (memberRefp) {
            // For memberRefp, find the leftmost varref to get the class
            AstNode* leftMostNodep = memberRefp->fromp();
            while (AstMemberRef* const nestedMemberRefp = VN_CAST(leftMostNodep, MemberRef)) {
                leftMostNodep = nestedMemberRefp->fromp();
            }
            if (AstNodeVarRef* const rootVarRefp = VN_CAST(leftMostNodep, NodeVarRef)) {
                return VN_AS(rootVarRefp->varp()->user2p(), NodeModule);
            }
            return VN_AS(memberRefp->user2p(), NodeModule);
        }
        return VN_AS(varp->user2p(), NodeModule);
    }
    // Whether a data type has an enum part, which a sub-object member gets no range for
    static bool hasEnumPart(const AstNodeDType* dtypep) {
        dtypep = dtypep->skipRefToEnump();
        if (VN_IS(dtypep, EnumDType)) return true;
        if (const AstNodeUOrStructDType* const sdtypep = VN_CAST(dtypep, NodeUOrStructDType)) {
            for (const AstMemberDType* const memberp : sdtypep->memberspList()) {
                if (hasEnumPart(memberp->subDTypep())) return true;
            }
            return false;
        }
        const AstNodeDType* const subp = dtypep->subDTypep();
        return subp && hasEnumPart(subp);
    }
    // Whether the solver variable of a sub-object member may follow the handles of its path to
    // the objects they refer to: no rand_mode can exclude a part of the path, and the object
    // has no enum member
    static bool hasRandEnumPart(const AstClass* classp) {
        for (; classp; classp = classp->extendsp() ? classp->extendsp()->classp() : nullptr) {
            for (const AstNode* itemp = classp->membersp(); itemp; itemp = itemp->nextp()) {
                const AstVar* const varp = VN_CAST(itemp, Var);
                if (varp && varp->isRand() && hasEnumPart(varp->dtypep())) return true;
            }
        }
        return false;
    }
    static bool followsHandles(const AstMemberRef* memberRefp) {
        if (hasRandEnumPart(VN_CAST(memberRefp->varp()->user2p(), Class))) return false;
        // The path is a MemberRef chain down to a variable reference
        const AstNodeExpr* exprp = memberRefp;
        while (true) {
            const AstMemberRef* const refp = VN_CAST(exprp, MemberRef);
            const AstVar* const varp = refp ? refp->varp() : VN_AS(exprp, NodeVarRef)->varp();
            if (varp->lifetime().isStatic()
                || RandModeVars::randModeVarp(VN_CAST(varp->user2p(), Class))) {
                return false;
            }
            if (!refp) return true;
            exprp = refp->fromp();
        }
    }
    // A static member of a class neither base nor derived of this class, e.g. of a rand
    // sub-object, so not of this object
    bool isForeignStatic(const AstVar* varp) const {
        const AstClass* const declClassp = VN_CAST(varp->user2p(), Class);
        return m_classp && varp->lifetime().isStatic() && declClassp
               && !AstClass::isClassRelated(m_classp, declClassp);
    }
    // Mark the expressions the constraint only ever needs to hold: its own, and from those the
    // operands of conjunctions and disjunctions, implied sides and the values of conditions
    void markPositive(const AstNode* nodep) {
        m_positives.emplace(nodep);
        const AstNodeBiop* const biopp = VN_CAST(nodep, NodeBiop);
        if (biopp && (VN_IS(biopp, LogAnd) || VN_IS(biopp, LogOr))) {
            markPositive(biopp->lhsp());
            markPositive(biopp->rhsp());
        } else if (const AstLogIf* const ifp = VN_CAST(nodep, LogIf)) {
            markPositive(ifp->rhsp());
        } else if (const AstCond* const condp = VN_CAST(nodep, Cond)) {
            markPositive(condp->thenp());
            markPositive(condp->elsep());
        }
    }
    // A variable of the solve, or a member of one, that rand_mode cannot make state
    static bool isSolverVarRef(const AstNode* nodep) {
        const AstVarRef* const refp = VN_CAST(nodep, VarRef);
        const AstMemberRef* const memberRefp = VN_CAST(nodep, MemberRef);
        const AstVar* const varp = refp ? refp->varp() : memberRefp ? memberRefp->varp() : nullptr;
        return varp && nodep->user1() && !RandomizeMode{.asUQuad = varp->user1()}.usesMode;
    }
    // Add the operands of an expression whose solver text is exact although they are not integral:
    // the array and key of an element (the array at a random index only if it is a solver array),
    // the struct or object of a member, the array of size() or sum(), the arrays of a compare of
    // their elements, and solver arrays a positive '==' compares
    void addExactOperands(const AstNodeExpr* nodep,
                          std::unordered_set<const AstNode*>& exactsr) const {
        const AstNodeBiop* const cmpp = VN_CAST(nodep, NodeBiop);
        if (const AstNodeSel* const selp = VN_CAST(nodep, NodeSel)) {
            if (!selp->bitp()->user1() || isSolverVarRef(selp->fromp())) {
                exactsr.emplace(selp->fromp());
            }
            exactsr.emplace(selp->bitp());
        } else if (const AstStructSel* const structSelp = VN_CAST(nodep, StructSel)) {
            exactsr.emplace(structSelp->fromp());
        } else if (const AstMemberRef* const memberRefp = VN_CAST(nodep, MemberRef)) {
            exactsr.emplace(memberRefp->fromp());
        } else if (const AstCMethodHard* const methodp = VN_CAST(nodep, CMethodHard)) {
            if (methodp->method() == VCMethod::DYN_SIZE
                || methodp->method() == VCMethod::ARRAY_R_SUM) {
                exactsr.emplace(methodp->fromp());
            }
        } else if (cmpp && (VN_IS(cmpp, Eq) || VN_IS(cmpp, Neq))
                   && isElementwiseCompare(cmpp, m_positives.count(cmpp))) {
            exactsr.emplace(cmpp->lhsp());
            exactsr.emplace(cmpp->rhsp());
            if (const AstCvtUnpackToUnpack* const cvtp
                = VN_CAST(cmpp->rhsp(), CvtUnpackToUnpack)) {
                exactsr.emplace(cvtp->fromp());
            }
        } else if (const AstEq* const eqp = VN_CAST(nodep, Eq)) {
            if (m_positives.count(eqp) && isSolverVarRef(eqp->lhsp())
                && isSolverVarRef(eqp->rhsp())) {
                exactsr.emplace(eqp->lhsp());
                exactsr.emplace(eqp->rhsp());
            }
        }
    }
    // Reads a soft constraint emitted on its own before it is lowered. It keeps substring
    // matching where the solver text of an operand is not exact, and it also references the
    // variables it reads before the solve, such as dist weights, which never reach the solver path
    class SoftOperandVisitor final : public VNVisitorConst {
        ConstraintExprVisitor& m_parent;  // Visitor lowering the constraint
        std::unordered_set<const AstNode*> m_exacts;  // Operands whose solver text is exact
        void visit(AstNode* nodep) override {
            if (const AstNodeExpr* const exprp = VN_CAST(nodep, NodeExpr)) {
                m_parent.addExactOperands(exprp, m_exacts);
                if (!exprp->dtypep()->skipRefp()->isIntegralOrPacked() && !m_exacts.count(exprp)) {
                    m_parent.m_constraintMatchByText = true;
                }
                if (const AstVar* const varp = randPathVarp(exprp)) {
                    m_parent.m_softIdsp->insert(m_parent.softVarId(varp));
                }
            }
            iterateChildrenConst(nodep);
        }

    public:
        SoftOperandVisitor(ConstraintExprVisitor& parent, AstNodeExpr* exprp)
            : m_parent{parent} {
            iterateConst(exprp);
        }
    };
    // The variable of a variable or member path through rand handles, if it is a rand variable
    // that is not a handle
    static const AstVar* randPathVarp(const AstNodeExpr* exprp, bool leaf = true) {
        const AstMemberRef* const memberRefp = VN_CAST(exprp, MemberRef);
        const AstNodeVarRef* const refp = VN_CAST(exprp, NodeVarRef);
        const AstVar* const varp = memberRefp ? memberRefp->varp() : refp ? refp->varp() : nullptr;
        if (!varp || !varp->isRand()) return nullptr;
        const AstNodeDType* dtypep = varp->dtypep()->skipRefp();
        while (dtypep->isNonPackedArray()) dtypep = dtypep->subDTypep()->skipRefp();
        if (leaf && VN_IS(dtypep, ClassRefDType)) return nullptr;
        return !memberRefp || randPathVarp(memberRefp->fromp(), false) ? varp : nullptr;
    }

    AstBegin* getInitp(AstVar* const varp, const bool memberrefOrStructSel,
                       AstNodeModule* const classp) const {
        if (m_inlineInitBlockp) return m_inlineInitBlockp;
        // Only this class's solver handles a foreign static; its own class still randomizes it
        if (!isForeignStatic(varp)) varp->user3(true);
        if (memberrefOrStructSel) {
            if (AstNodeFTask* const taskp
                = VN_AS(m_memberMap.findMember(classp, "randomize"), NodeFTask)) {
                return newInitBlockp(taskp);
            }
            // Inherited rand members may belong to a base class
            // that has no randomize(); use the caller's function
            if (m_memberrefInitTaskp) return newInitBlockp(m_memberrefInitTaskp);
            classp->v3fatalSrc("No randomize() in class");
        } else {
            AstNodeFTask* const taskp = VN_AS(m_memberMap.findMember(classp, "new"), NodeFTask);
            UASSERT_OBJ(taskp, classp, "No new() in class");
            return newInitBlockp(taskp);
        }
        return nullptr;
    }

    void createWriteVarForClassFields(AstClass* const elemClassp, const std::string& smtName,
                                      AstVar* const iterVarp, const bool isUnpackedClassRefArray,
                                      const bool follows, AstNodeModule* const classOrPackagep,
                                      AstVar* const varp, AstIf* const ifNonNullp) const {
        FileLine* const fl = varp->fileline();
        AstNodeModule* const varClassp = VN_AS(varp->user2p(), NodeModule);
        // Elements that follow are named as constraints name them, with the index width of a
        // select from the array
        const std::string idxFmt = follows ? "%x"
                                   : isUnpackedClassRefArray
                                       ? "%0x"
                                       : keyHexFormat(iterVarp->dtypep()->skipRefp());
        const int idxWidth
            = follows ? selectIndexWidth(VN_AS(varp->dtypep()->skipRefp(), UnpackArrayDType))
                      : iterVarp->width();

        for (const AstClass* cp = elemClassp; cp;
             cp = cp->extendsp() ? cp->extendsp()->classp() : nullptr) {
            for (AstNode* const mnodep : cp->memberspList()) {
                AstVar* const memberVarp = VN_CAST(mnodep, Var);
                if (!memberVarp || !memberVarp->rand().isRandomizable()) continue;
                AstNodeDType* const memberDtp = memberVarp->dtypep()->skipRefp();
                if (VN_IS(memberDtp, ClassRefDType) || memberDtp->isNonPackedArray()) continue;
                const int memberWidth = memberDtp->width();

                AstVarRef* const arrayWrRefp = new AstVarRef{fl, varClassp, varp, VAccess::WRITE};
                arrayWrRefp->classOrPackagep(classOrPackagep);
                AstNodeExpr* const atWritep
                    = newSel(fl, arrayWrRefp, new AstVarRef{fl, iterVarp, VAccess::READ});
                AstMemberRef* const memberRefp = new AstMemberRef{fl, atWritep, memberVarp};

                AstCMethodHard* const writeVarp
                    = new AstCMethodHard{fl,
                                         new AstVarRef{fl, VN_AS(m_genp->user2p(), NodeModule),
                                                       m_genp, VAccess::READWRITE},
                                         VCMethod::RANDOMIZER_WRITE_VAR};
                writeVarp->dtypeSetVoid();
                writeVarp->addPinsp(memberRefp);
                writeVarp->addPinsp(
                    new AstConst{fl, AstConst::Unsized64{}, static_cast<uint64_t>(memberWidth)});
                writeVarp->addPinsp(
                    new AstSFormatF{fl, smtName + "." + idxFmt + "." + memberVarp->name(), false,
                                    adjustWidth(fl, new AstVarRef{fl, iterVarp, VAccess::READ},
                                                idxWidth, VSigning::UNSIGNED)});
                writeVarp->addPinsp(new AstConst{fl, AstConst::Unsized64{}, 0ULL});
                ifNonNullp->addThensp(writeVarp->makeStmt());
            }
        }
    }

    // Whether the members of the elements of a fixed-size rand handle array may follow the
    // elements to the objects they refer to, under the same conditions as a sub-object member
    static bool followsElements(const AstVar* const varp, AstClass* const elemClassp) {
        return VN_IS(varp->dtypep()->skipRefp(), UnpackArrayDType) && !varp->lifetime().isStatic()
               && !RandModeVars::randModeVarp(VN_AS(varp->user2p(), NodeModule))
               && !RandModeVars::randModeVarp(elemClassp) && !hasRandEnumPart(elemClassp);
    }
    void createSolverArrayHandle(AstVar* const varp, AstClassRefDType* elemClassRefDtp,
                                 AstNodeModule* const classOrPackagep,
                                 const bool isUnpackedClassRefArray,
                                 const std::string& smtName) const {
        FileLine* const fl = varp->fileline();
        AstClass* const elemClassp = elemClassRefDtp->classp();
        AstNodeModule* const varClassp = VN_AS(varp->user2p(), NodeModule);

        AstVar* const iterVarp = new AstVar{fl, VVarType::BLOCKTEMP, m_uniqueNames.get("__Vi"),
                                            varp->findUInt32DType()};
        iterVarp->funcLocal(true);
        iterVarp->lifetime(VLifetime::AUTOMATIC_EXPLICIT);
        // Associative array elements are reached by key, walked with first()/next()
        AstAssocArrayDType* const assocDtp = VN_CAST(varp->dtypep()->skipRefp(), AssocArrayDType);
        AstVar* const idxVarp = assocDtp
                                    ? new AstVar{fl, VVarType::BLOCKTEMP,
                                                 m_uniqueNames.get("__Vk"), assocDtp->keyDTypep()}
                                    : iterVarp;

        AstNodeStmt* const stmtsp
            = new AstAssign{fl, new AstVarRef{fl, iterVarp, VAccess::WRITE}, new AstConst{fl, 0}};

        AstNodeExpr* sizep;
        if (isUnpackedClassRefArray) {
            const int arraySize
                = VN_AS(varp->dtypep()->skipRefp(), UnpackArrayDType)->elementsConst();
            sizep = new AstConst{fl, static_cast<uint32_t>(arraySize)};
        } else {
            AstVarRef* const arraySizeRefp = new AstVarRef{fl, varClassp, varp, VAccess::READ};
            arraySizeRefp->classOrPackagep(classOrPackagep);
            AstCMethodHard* const dynSizep
                = new AstCMethodHard{fl, arraySizeRefp, VCMethod::DYN_SIZE, nullptr};
            dynSizep->dtypeSetUInt32();
            sizep = dynSizep;
        }

        AstLoop* const loopp = new AstLoop{fl};
        stmtsp->addNext(loopp);
        loopp->addStmtsp(new AstLoopTest{
            fl, loopp, new AstLt{fl, new AstVarRef{fl, iterVarp, VAccess::READ}, sizep}});

        AstVarRef* const arrayReadRefp = new AstVarRef{fl, varClassp, varp, VAccess::READ};
        arrayReadRefp->classOrPackagep(classOrPackagep);
        AstNodeExpr* const atReadp
            = newSel(fl, arrayReadRefp, new AstVarRef{fl, idxVarp, VAccess::READ});
        AstIf* const ifNonNullp
            = new AstIf{fl, new AstNeq{fl, atReadp, new AstConst{fl, AstConst::Null{}}}, nullptr};
        loopp->addStmtsp(ifNonNullp);

        const bool follows = followsElements(varp, elemClassp);
        createWriteVarForClassFields(elemClassp, smtName, idxVarp, isUnpackedClassRefArray,
                                     follows, classOrPackagep, varp, ifNonNullp);

        loopp->addStmtsp(new AstAssign{
            fl, new AstVarRef{fl, iterVarp, VAccess::WRITE},
            new AstAdd{fl, new AstConst{fl, 1}, new AstVarRef{fl, iterVarp, VAccess::READ}}});

        varp->user3(true);
        // Elements may be replaced after construction, so following elements are bound on each
        // call, in the randomize() of the class whose constraint reads them
        AstBegin* const initp = getInitp(varp, follows, follows ? m_classp : varClassp);
        if (follows) initp->addStmtsp(newFollowStorageStmtp(fl, true));
        // At the beginning, so declared before referenced
        initp->addDeclsp(iterVarp);
        if (assocDtp) {
            idxVarp->funcLocal(true);
            initp->addDeclsp(idxVarp);
            AstCMethodHard* const firstp
                = new AstCMethodHard{fl, arrayReadRefp->cloneTree(false), VCMethod::ASSOC_FIRST,
                                     new AstVarRef{fl, idxVarp, VAccess::READWRITE}};
            firstp->dtypeSetInt();
            AstCMethodHard* const nextp = firstp->cloneTree(false);
            nextp->method(VCMethod::ASSOC_NEXT);
            initp->addStmtsp(firstp->makeStmt());
            loopp->addStmtsp(nextp->makeStmt());
        }
        initp->addStmtsp(stmtsp);
        if (follows) initp->addStmtsp(newFollowStorageStmtp(fl, false));
    }

    AstNodeStmt* newFollowStorageStmtp(FileLine* fl, bool flag) const {
        AstCMethodHard* const callp = new AstCMethodHard{
            fl, new AstVarRef{fl, VN_AS(m_genp->user2p(), NodeModule), m_genp, VAccess::READWRITE},
            VCMethod::RANDOMIZER_FOLLOW_STORAGE, new AstConst{fl, AstConst::BitTrue{}, flag}};
        callp->dtypeSetVoid();
        return callp->makeStmt();
    }

    void createSolverVarHandle(AstVar* const varp, const bool structSelOrCMeth,
                               const bool isGlobalConstrained, const bool foreignStatic,
                               const RandomizeMode randMode, AstMemberRef* const memberRefp,
                               const std::string& smtName, AstNodeModule* const classOrPackagep,
                               AstNodeModule* const classp, AstBegin* const initp) {
        uint32_t unpackedDims = 0;
        if (varp->dtypeSkipRefp()->isNonPackedArray()) {
            unpackedDims = varp->dtypep()->dimensions(false).second;
        }
        if (VN_IS(varp->dtypeSkipRefp(), StructDType)
            && !VN_AS(varp->dtypeSkipRefp(), StructDType)->packed()) {
            markStructConstrainedRandRecurse(varp->dtypeSkipRefp());
            unpackedDims = 1;
        }
        AstCMethodHard* const methodp = new AstCMethodHard{
            varp->fileline(),
            new AstVarRef{varp->fileline(), VN_AS(m_genp->user2p(), NodeModule), m_genp,
                          VAccess::READWRITE},
            VCMethod::RANDOMIZER_WRITE_VAR};
        methodp->dtypeSetVoid();
        if (memberRefp) {
            methodp->addPinsp(memberRefp);
        } else {
            AstVarRef* const varRefp
                = new AstVarRef{varp->fileline(), classp, varp, VAccess::WRITE};
            varRefp->classOrPackagep(classOrPackagep);
            methodp->addPinsp(varRefp);
        }
        const size_t width = SmtUtil::arrayElementDTypep(varp->dtypep())->width();
        methodp->addPinsp(new AstConst{varp->fileline(), AstConst::Unsized64{}, width});
        AstNodeExpr* const varnamep = new AstCExpr{varp->fileline(), AstCExpr::Pure{},
                                                   "\"" + smtName + "\"", varp->width()};
        varnamep->dtypep(varp->dtypep());
        methodp->addPinsp(varnamep);
        methodp->addPinsp(
            new AstConst{varp->dtypep()->fileline(), AstConst::Unsized64{}, unpackedDims});
        // The rand_mode of a globalConstrained sub-object member or of a foreign
        // static is not in this generator's rand_mode arrays
        const bool foreignMode = (isGlobalConstrained && memberRefp) || foreignStatic;
        if (randMode.usesMode && !foreignMode) {
            methodp->addPinsp(
                new AstConst{varp->fileline(), AstConst::Unsized64{}, randMode.index});
        }
        // A foreignMode variable with rand_mode is always registered (keeps it in the
        // solver for constraint evaluation), with its disabled state toggled so the
        // solver skips write-back when rand_mode is off.
        const bool follows = memberRefp && followsHandles(memberRefp);
        if (follows) initp->addStmtsp(newFollowStorageStmtp(varp->fileline(), true));
        initp->addStmtsp(methodp->makeStmt());
        if (follows) initp->addStmtsp(newFollowStorageStmtp(varp->fileline(), false));
        if (varp->lifetime().isStatic() && randMode.usesMode) {
            AstCMethodHard* const markp = new AstCMethodHard{
                varp->fileline(),
                new AstVarRef{varp->fileline(), VN_AS(m_genp->user2p(), NodeModule), m_genp,
                              VAccess::READWRITE},
                VCMethod::RANDOMIZER_MARK_VAR_STATIC};
            AstNodeExpr* const namep = new AstCExpr{varp->fileline(), AstCExpr::Pure{},
                                                    "\"" + smtName + "\"", varp->width()};
            namep->dtypep(varp->dtypep());
            markp->addPinsp(namep);
            markp->addPinsp(newReadCopyp(methodp->pinsp()));
            markp->dtypeSetVoid();
            initp->addStmtsp(markp->makeStmt());
        }
        if (foreignMode && randMode.usesMode) {
            setRandMode(varp, memberRefp, methodp->pinsp(), smtName, randMode, initp);
        }
        // If randc, also emit markRandc() for cyclic tracking
        if (varp->isRandC()) markRandc(varp, smtName, initp);
    }

    AstNodeExpr* createVarExprp(AstNodeVarRef* nodep, const RandomizeMode randMode,
                                const std::string& smtName, const bool isGlobalConstrained,
                                AstMemberRef* memberRefp, AstVar* const varp) {
        // Use AstSFormatF (not AstConst{String}) to prevent editFormat/V3Const
        // from reformatting the SMT variable name into a hex literal
        AstNodeExpr* exprp = new AstSFormatF{
            nodep->fileline(), m_nestedAccessp ? nodep->name() : smtName, false, nullptr};
        if (!randMode.usesMode) {
            // Global constraints keep nodep alive for write_var processing
            if (!isGlobalConstrained) VL_DO_DANGLING(pushDeletep(nodep), nodep);
            return exprp;
        }

        // Get const format, using memberRefp if available for correct width/value
        AstNodeExpr* constFormatp
            = memberRefp ? getConstFormat(memberRefp->cloneTree(false)) : getConstFormat(nodep);

        exprp = new AstCond{varp->fileline(), newRandModeBitp(varp, memberRefp, randMode.index),
                            exprp, constFormatp};
        exprp->user1(true);  // Mark as formatted
        return exprp;
    }

    AstNodeExpr* newRandModeBitp(AstVar* const varp, AstMemberRef* const memberRefp,
                                 const uint32_t index) {
        // Static rand vars route through the var's owning class's static array
        // (may differ from m_classp when the rand var lives in a sub-object).
        AstNodeExpr* randModeAccessp = newStaticRandModeRefp(varp);
        if (!randModeAccessp && memberRefp) {
            AstNodeModule* const varClassp = VN_AS(varp->user2p(), NodeModule);
            AstVar* const effectiveRandModeVarp = RandModeVars::randModeVarp(varClassp);
            if (effectiveRandModeVarp) {
                // Member's class has randmode, use it
                AstNodeExpr* parentAccessp = memberRefp->fromp()->cloneTree(false);
                AstMemberRef* randModeRefp
                    = new AstMemberRef{varp->fileline(), parentAccessp, effectiveRandModeVarp};
                randModeRefp->dtypep(effectiveRandModeVarp->dtypep());
                randModeAccessp = randModeRefp;
            } else {
                // Member's class has no randmode, use current scope's randmode
                UASSERT_OBJ(m_randModeVarp, varp, "No m_randModeVarp");
                randModeAccessp
                    = new AstVarRef{varp->fileline(), VN_AS(m_randModeVarp->user2p(), NodeModule),
                                    m_randModeVarp, VAccess::READ};
            }
        } else if (!randModeAccessp) {
            UASSERT_OBJ(m_randModeVarp, varp, "No m_randModeVarp");
            randModeAccessp
                = new AstVarRef{varp->fileline(), VN_AS(m_randModeVarp->user2p(), NodeModule),
                                m_randModeVarp, VAccess::READ};
        }

        AstDynArraySel* const atp = new AstDynArraySel{varp->fileline(), randModeAccessp,
                                                       new AstConst{varp->fileline(), index}};
        atp->dtypeSetUInt32();
        return atp;
    }

    // Wrap a read through an index narrower than 32 bits so that an index outside the container
    // reads the default value (IEEE 1800-2023 7.4.6)
    AstCond* makeBoundedElementp(AstNodeSel* nodep) {
        AstNodeExpr* const bitp = nodep->bitp();
        const AstNodeVarRef* const refp = VN_CAST(nodep->fromp(), NodeVarRef);
        // The size variable is not solved for an array that rand_mode can make state
        if (!refp || RandomizeMode{.asUQuad = refp->varp()->user1()}.usesMode) return nullptr;
        if (bitp->width() >= 32 || m_structSel
            || !nodep->dtypep()->skipRefp()->isIntegralOrPacked() || !m_classSizedArraysp
            || !m_classSizedArraysp->count(refp->varp())) {
            return nullptr;
        }
        FileLine* const fl = nodep->fileline();
        AstVar* const sizeVarp = VN_AS(refp->varp()->user4p(), Var);
        UASSERT_OBJ(sizeVarp, refp, "Class-sized array without a size variable");
        AstNodeExpr* const sizep
            = new AstVarRef{fl, VN_AS(sizeVarp->user2p(), NodeModule), sizeVarp, VAccess::READ};
        sizep->user1(true);
        bitp->unlinkFrBack();
        AstNodeExpr* const indexp = bitp->isSigned()
                                        ? static_cast<AstNodeExpr*>(new AstExtendS{fl, bitp, 32})
                                        : static_cast<AstNodeExpr*>(new AstExtend{fl, bitp, 32});
        indexp->user1(bitp->user1());
        nodep->bitp(indexp);
        AstLt* const validp = new AstLt{fl, indexp->cloneTreePure(false), sizep};
        validp->user1(true);
        VNRelinker relinker;
        nodep->unlinkFrBack(&relinker);
        AstCond* const condp = new AstCond{
            fl, validp, nodep, new AstConst{fl, AstConst::WidthedValue{}, nodep->width(), 0}};
        condp->dtypeFrom(nodep);
        condp->user1(true);
        relinker.relink(condp);
        return condp;
    }

    // Element of a dynamic array or queue, counted from the front
    void visitElementSel(AstNodeSel* nodep) {
        if (editFormat(nodep)) return;
        if (AstCond* const condp = makeBoundedElementp(nodep)) {
            iterate(condp);
            return;
        }
        FileLine* const fl = nodep->fileline();

        addStringNamePart(nodep->bitp(), "%x");
        const bool indexIsRand = nodep->bitp()->exists([](const AstNodeVarRef* const vrefp) {
            return vrefp->varp()->rand().isRandomizable();
        });
        // Keeps substring matching where the solver text of a random index of another width
        // than the array's index is not exact
        if (nodep->bitp()->user1() && nodep->bitp()->width() != SMT_INDEX_WIDTH) {
            m_constraintMatchByText = true;
        }
        if (nodep->fromp()->user1()) {
            // Queue/dynamic element: pre-edit clone for the rand_mode hoist, non-rand index
            // only. A std::randomize() with-clause argument carries no rand qualifier of its
            // own but is still part of the solve.
            {
                const AstNode* const basep = nodep->baseFromp(true);
                if (basep->name() == "__Vthis"
                    && VN_AS(basep->backp(), MemberRef)->varp()->isRand()) {
                    nodep->fromp()->v3warn(E_UNSUPPORTED,
                                           "Unsupported: Complex expression captured from "
                                           "current scope with randomized variable");
                    return;
                }
            }
            AstNodeExpr* const origp = indexIsRand ? nullptr : nodep->cloneTree(false);
            const AstVarRef* const baseRefp
                = m_structSel ? VN_CAST(nodep->fromp()->baseFromp(true), VarRef) : nullptr;
            if (baseRefp && VN_IS(nodep->bitp(), Const)
                && VN_IS(baseRefp->varp()->dtypep()->skipRefp(), DynArrayDType)
                && m_prepareConstrainedArraysp) {
                AstNodeExpr* const indexp = nodep->bitp()->cloneTreePure(false);
                AstNodeExpr* const arrayp = nodep->fromp()->cloneTreePure(false);
                AstCMethodHard* const currentSizep
                    = new AstCMethodHard{fl, arrayp->cloneTreePure(false), VCMethod::DYN_SIZE};
                currentSizep->dtypeSetInt();
                AstNodeExpr* inRangeRequiredp = new AstLogAnd{
                    fl,
                    new AstLteS{fl, new AstConst{fl, AstConst::WidthedValue{}, indexp->width(), 0},
                                indexp->cloneTreePure(false)},
                    new AstGteS{fl, indexp->cloneTreePure(false), currentSizep}};
                // An array not randomized in this call keeps its size (IEEE 1800-2023 18.4)
                const RandomizeMode randMode = {.asUQuad = baseRefp->varp()->user1()};
                if (randMode.usesMode) {
                    inRangeRequiredp = new AstLogAnd{
                        fl, newRandModeBitp(baseRefp->varp(), nullptr, randMode.index),
                        inRangeRequiredp};
                }
                AstCMethodHard* const resizep = new AstCMethodHard{
                    fl, arrayp, VCMethod::DYN_RESIZE, new AstAdd{fl, indexp, new AstConst{fl, 1}}};
                resizep->dtypeSetVoid();
                m_prepareConstrainedArraysp->addStmtsp(
                    new AstIf{fl, inRangeRequiredp, resizep->makeStmt()});
            }
            AstCMethodHard* const sizep
                = m_structSel ? new AstCMethodHard{fl, nodep->fromp()->cloneTreePure(false),
                                                   VCMethod::DYN_SIZE}
                              : nullptr;
            AstNodeExpr* const originalBitp = nodep->bitp();
            const bool solverIndex = originalBitp->user1();
            // Before the index is converted, which takes an expression index apart
            AstLogAnd* const condp
                = m_structSel
                      ? new AstLogAnd{fl,
                                      new AstLteS{fl,
                                                  new AstConst{fl, AstConst::WidthedValue{},
                                                               originalBitp->width(), 0},
                                                  originalBitp->cloneTreePure(false)},
                                      new AstLtS{fl, originalBitp->cloneTreePure(false), sizep}}
                      : nullptr;
            iterateChildren(nodep);
            AstNodeExpr* const bitp = nodep->bitp()->unlinkFrBack();
            AstSFormatF* newp;
            if (m_structSel) {
                if (AstSFormatF* const sformatfp = VN_CAST(bitp, SFormatF)) {
                    sformatfp->solverIndex(solverIndex);
                    sformatfp->name("%x");
                }
                AstNodeExpr* const argsp = AstNode::addNext(nodep->fromp()->unlinkFrBack(), bitp);
                sizep->dtypeSetInt();
                m_conditionp = m_conditionp ? new AstLogAnd{fl, m_conditionp, condp} : condp;
                newp = new AstSFormatF{fl, "%s.%s", false, argsp};
            } else {
                newp = createSolverArrDerefp(fl, nodep->fromp()->unlinkFrBack(), bitp);
            }
            nodep->replaceWith(newp);
            VL_DO_DANGLING(pushDeletep(nodep), nodep);
            if (origp && !hoistRandModeOverSelectAndMember(newp, origp)) {
                VL_DO_DANGLING(origp->deleteTree(), origp);
            }

        } else {
            if (indexIsRand) {
                nodep->v3warn(E_UNSUPPORTED,
                              "Unsupported: Randomization of an index to a non-random variable");
            }
            editRuntimeFormat(nodep);
        }
    }

    static bool usesRandMode(const AstVar* const varp) {
        const RandomizeMode randMode = {.asUQuad = varp->user1()};
        return randMode.usesMode;
    }
    // Array type when a member read through a solver-chosen index into a rand fixed-size array
    // of class handles is lowered as a choice among the elements' members, else nullptr
    const AstUnpackArrayDType* elementChoiceDTypep(const AstMemberRef* const nodep,
                                                   const AstArraySel* const arraySelp,
                                                   const AstVar* const arrayVarp,
                                                   const AstClass* const elemClassp) const {
        if (!arraySelp->bitp()->user1() || !arrayVarp->rand().isRandomizable()) return nullptr;
        // An index read through a handle keeps the nested access lowering, and the cost linear;
        // decided before the index is converted, so not by a flag set while converting it
        if (arraySelp->bitp()->exists([](const AstMemberRef*) { return true; })) return nullptr;
        const AstUnpackArrayDType* const adtypep
            = VN_AS(arrayVarp->dtypep()->skipRefp(), UnpackArrayDType);
        if (adtypep->elementsConst() > RAND_INDEX_ELEMENTS_MAX
            || !indexAsWrittenp(arraySelp, adtypep->lo())) {
            return nullptr;
        }
        // Forms with separate bugs: rand_mode(), a derived element's constraints, non-integral
        if (!nodep->dtypep()->skipRefp()->isIntegralOrPacked() || usesRandMode(nodep->varp())
            || usesRandMode(arrayVarp) || elemClassp->isExtended()) {
            return nullptr;
        }
        return adtypep;
    }
    // Member of a fixed-size array element at a solver-chosen index, as a choice among the
    // members at each constant index. An index past the array selects a null handle, whose
    // member does not exist (IEEE 1800-2023 8.4), so the constraint reading it must not hold.
    AstNodeExpr* newElementChoicep(AstMemberRef* const nodep, AstArraySel* const arraySelp,
                                   const AstUnpackArrayDType* const adtypep) {
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* const bitp = arraySelp->bitp();
        AstNodeExpr* const writtenIndexp = indexAsWrittenp(arraySelp, adtypep->lo());
        AstNodeExpr* choicep = new AstConst{fl, AstConst::WidthedValue{}, nodep->width(), 0};
        for (uint32_t i = adtypep->elementsConst(); i-- > 0;) {
            AstConst* const indexp = new AstConst{fl, AstConst::WidthedValue{}, bitp->width(), i};
            AstMemberRef* const elemp = nodep->cloneTree(false);
            // The clone selects through the same ArraySel as the member read
            AstNodeExpr* const elemBitp = VN_AS(elemp->fromp(), ArraySel)->bitp();
            elemBitp->replaceWith(indexp->cloneTree(false));
            VL_DO_DANGLING(elemBitp->deleteTree(), elemBitp);
            AstEq* const eqp = new AstEq{fl, bitp->cloneTreePure(false), indexp};
            eqp->user1(true);
            choicep = new AstCond{fl, eqp, elemp, choicep};
            choicep->user1(true);
        }
        if (mayBeInvalid(writtenIndexp, adtypep)) {
            AstNodeExpr* existp = newInArrayp(
                newRebasedIndexp(writtenIndexp->cloneTreePure(false), adtypep->lo()), adtypep);
            if (!m_pathGuards.empty()) {
                existp = new AstLogIf{fl, newPathCondp(), existp};
                existp->user1(true);
            }
            m_elementsExistp
                = m_elementsExistp ? new AstLogAnd{fl, m_elementsExistp, existp} : existp;
            m_elementsExistp->user1(true);
        }
        return choicep;
    }
    static AstVar* sizedArrayp(const AstNodeExpr* fromp) {
        const AstNodeVarRef* const refp = VN_CAST(fromp, NodeVarRef);
        return refp && refp->varp()->user4p() ? refp->varp() : nullptr;
    }
    void markIterated(const AstNodeExpr* fromp) {
        if (AstVar* const arrVarp = sizedArrayp(fromp)) {
            m_iterates = true;
            m_elemArrays.insert(arrVarp);
            m_foreachArrays.insert(arrVarp);
        }
    }
    // Whether the elements of a size-constrained array are solved after its size: not enum
    // elements, as the element solve lacks their domain, nor a bounded queue, as the size solve
    // ignores the bound (separate bugs)
    static bool elementsAfterSizes(const AstVar* arrVarp) {
        const AstQueueDType* const queueDtp = VN_CAST(arrVarp->dtypep()->skipRefp(), QueueDType);
        if (queueDtp && queueDtp->boundp()) return false;
        const AstNodeDType* elemDtp = arrVarp->dtypep()->skipRefToEnump();
        while (elemDtp->isNonPackedArray()) elemDtp = elemDtp->subDTypep()->skipRefToEnump();
        return !VN_IS(elemDtp, EnumDType);
    }

    // VISITORS
    void visit(AstNodeVarRef* nodep) override {
        AstVar* varp = nodep->varp();
        if (varp->user4p()) {
            bool isSizeRef = false;
            if (AstCMethodHard* const methodp = VN_CAST(nodep->backp(), CMethodHard)) {
                if (methodp->method() == VCMethod::ASSOC_SIZE
                    || methodp->method() == VCMethod::DYN_SIZE) {
                    isSizeRef = true;
                }
            }
            if (!isSizeRef && m_sizeConstrainedArraysp) { m_sizeConstrainedArraysp->insert(varp); }
            m_elemArrays.insert(varp);
            m_plainSelect |= !m_foreachArrays.count(varp);
        }
        if (m_sizeSolvep) {
            const auto it = m_sizeSolvep->sizeVarArrays.find(varp);
            if (it != m_sizeSolvep->sizeVarArrays.end()) m_sizeArrays.insert(it->second);
        }

        // Check if this variable is marked as globally constrained
        const bool isGlobalConstrained = nodep->varp()->globalConstrained();

        AstMemberRef* memberRefp = nullptr;
        bool structSelOrCMeth = false;
        // Set below only when narrowing to one struct field/array element;
        // staying null means "check varp's own type" (see its use further down).
        AstNodeDType* selectedDtypep = nullptr;
        std::string smtName;
        if (m_nestedAccessp) {
            m_nestedAccessp->addVarNamePart(
                new AstSFormatF{varp->fileline(), nodep->name(), false, nullptr}, nodep->name());
            smtName = m_nestedAccessp->smtName();
            memberRefp = m_nestedAccessp->accessTree();
        } else if (VN_IS(nodep->backp(), MemberRef)) {
            // Build complete path from topmost MemberRef
            AstNode* topMemberRefp = nodep->backp();
            while (VN_IS(topMemberRefp->backp(), MemberRef)) {
                topMemberRefp = topMemberRefp->backp();
            }
            memberRefp = VN_AS(topMemberRefp, MemberRef)->cloneTree(false);
            smtName = buildMemberPath(memberRefp);
        } else if (isSelOrMethod(nodep->backp())) {
            // Build complete path for topmost StructSel, element select or CMethodHard
            AstNode* topNodep = nodep->backp();
            while (isSelOrMethod(topNodep->backp())) topNodep = topNodep->backp();

            structSelOrCMeth = true;
            selectedDtypep = VN_AS(topNodep, NodeExpr)->dtypep();

            memberRefp = VN_CAST(topNodep, MemberRef);
            if (memberRefp) smtName = buildMemberPath(memberRefp);

            // Above functions returned empty string, unrecognized node type,
            // Using nodep->name();
            if (smtName == "") smtName = SmtUtil::varName(nodep->name());
        } else {
            // No MemberRef, StructSel, element select or CMethodHard: just variable name
            smtName = SmtUtil::varName(nodep->name());
        }
        // Recorded so the runtime can tell constraints naming only randc variables apart
        // (#8058). A name matching no registered variable, as a nested access path formatted
        // at runtime does, must be taken as a non-randc variable, so its constraint is never
        // randc-only.
        UASSERT_OBJ(m_constraintVarsp, nodep,
                    "Variable reference outside a constraint expression");
        if (nodep->user1()) m_constraintVarsp->insert(smtName);
        // Keeps substring matching where the path is formatted at run time
        if (m_nestedAccessp) m_constraintMatchByText = true;

        if (memberRefp) varp = memberRefp->varp();
        if (m_softIdsp && nodep->user1()) m_softIdsp->insert(softVarId(varp));
        // The SMT translation assumes bit-vector operands and does not
        // type-check; embedding a real value produces a malformed width.
        // Check the selected field/element's type, not the whole
        // struct/array's -- a real sibling field elsewhere is irrelevant.
        if (SmtUtil::dtypeContainsReal(structSelOrCMeth ? selectedDtypep : varp->dtypep())) {
            nodep->v3warn(E_UNSUPPORTED, "Unsupported: real value in this constraint expression");
            return;
        }
        AstNodeModule* const classOrPackagep = nodep->classOrPackagep();
        const RandomizeMode randMode = {.asUQuad = varp->user1()};
        const bool foreignStatic = !memberRefp && isForeignStatic(varp);
        // Unless reached through rand class handles, a foreign static is a state variable
        // even when its rand_mode is used
        if ((!randMode.usesMode || foreignStatic) && editFormat(nodep)) return;
        // The expansion of an array reduction 'with' puts the loop variable of an enclosing one
        // in a nested 'with', where a class constraint's solver cannot take it
        if (varp->isTemp() && !m_inlineInitBlockp) {
            nodep->v3warn(E_UNSUPPORTED,
                          "Unsupported: Array reduction 'with' nested in an array reduction 'with'"
                          " in a constraint");
            return;
        }

        AstEnumDType* enumDtp = VN_CAST(varp->dtypep()->skipRefToEnump(), EnumDType);
        if (enumDtp && !m_nestedAccessp && m_rangeConstrainedEnums.emplace(smtName).second) {
            AstVar* genVarp = m_genp;
            if (m_classp && m_classp->user3p()) genVarp = VN_AS(m_classp->user3p(), Var);
            UASSERT_OBJ(genVarp, nodep, "No 'randomize' variable in m_genp or m_classp");
            AstNodeExpr* enumRangeExprp
                = createEnumConstraint(nodep->fileline(), smtName, enumDtp, genVarp);
            AstBegin* targetp = m_inlineInitBlockp;
            if (!targetp) {
                targetp
                    = newInitBlockp(SmtUtil::getCreateConstraintSetupFunc(m_classp, m_memberMap));
            }
            targetp->addStmtsp(enumRangeExprp->makeStmt());
        }

        // The handles are checked where an enabled constraint reads through them
        if (memberRefp && m_nullCheckFrompsp) {
            AstNodeExpr* const fromp = memberRefp->fromp();
            const auto sameAs
                = [fromp](const AstNodeExpr* checkedp) { return checkedp->sameTree(fromp); };
            if (std::none_of(m_nullCheckFrompsp->begin(), m_nullCheckFrompsp->end(), sameAs)) {
                m_nullCheckFrompsp->push_back(fromp->cloneTreePure(false));
            }
        }
        VNRelinker relinker;
        nodep->unlinkFrBack(&relinker);
        AstNodeExpr* const exprp
            = createVarExprp(nodep, randMode, smtName, isGlobalConstrained, memberRefp, varp);
        relinker.relink(exprp);

        // Global / inline / class-level member-select refs key on the full path
        // (so same-type sub-objects c1.x, c2.x stay distinct), and a foreign static
        // is registered in each class using it; a plain class-level variable keys
        // on user3(). Inline 'with' dedups per function (own solver).
        const bool perClass = isGlobalConstrained || memberRefp || foreignStatic;
        const bool alreadyWritten = m_inlineInitBlockp ? m_inlineWrittenVars.count(smtName) > 0
                                    : perClass         ? m_writtenVars.count(smtName) > 0
                                                       : varp->user3();
        const bool shouldWriteVar = !alreadyWritten;
        if (shouldWriteVar) {
            // Track this variable path as written
            if (m_inlineInitBlockp)
                m_inlineWrittenVars.insert(smtName);
            else if (perClass)
                m_writtenVars.insert(smtName);
            // For global constraints, delete nodep after processing
            if (isGlobalConstrained && !nodep->backp()) VL_DO_DANGLING(pushDeletep(nodep), nodep);

            bool isClassRefArray = false;
            bool isUnpackedClassRefArray = false;
            AstClassRefDType* elemClassRefDtp = nullptr;
            {
                AstNodeDType* varDtp = varp->dtypep()->skipRefp();
                if (varDtp->isNonPackedArray()) {
                    AstNodeDType* const elemDtp = varDtp->subDTypep()->skipRefp();
                    elemClassRefDtp = VN_CAST(elemDtp, ClassRefDType);
                    if (elemClassRefDtp) {
                        isClassRefArray = true;
                        isUnpackedClassRefArray = VN_IS(varDtp, UnpackArrayDType);
                    }
                }
            }

            // A foreign static is registered in this class's randomize(), where its rand_mode,
            // held by its own class, is applied on each call
            AstNodeModule* const classp
                = foreignStatic ? m_classp : getLeftmostVarModulep(memberRefp, varp);
            AstBegin* initp
                = getInitp(varp, memberRefp || structSelOrCMeth || foreignStatic, classp);
            AstIf* nonNullp = nullptr;
            if (memberRefp && !m_inlineInitBlockp) {
                AstBegin* const thenp = new AstBegin{memberRefp->fileline(), "", nullptr, true};
                nonNullp = newNonNullIfp(memberRefp, thenp);
                initp->addStmtsp(nonNullp);
                initp = thenp;
                addRemoveVar(nonNullp, varp, smtName);
            }
            if (m_nestedAccessp) {
                AstMemberRef* const registeredp = m_nestedAccessp->topMemberRefp();
                AstStmtExpr* const writeVarStmtp = m_nestedAccessp->makeWriteVarStmt(varp, m_genp);
                addRegistrationStmt(writeVarStmtp, initp);
                if (isGlobalConstrained && memberRefp && randMode.usesMode) {
                    setRandMode(varp, memberRefp, registeredp, smtName, randMode, initp);
                }
                // If randc, also emit markRandc() for cyclic tracking
                if (varp->isRandC()) markRandc(varp, smtName, initp);
            } else if (isClassRefArray && !memberRefp) {
                createSolverArrayHandle(varp, elemClassRefDtp, classOrPackagep,
                                        isUnpackedClassRefArray, smtName);
            } else {
                createSolverVarHandle(varp, structSelOrCMeth, isGlobalConstrained, foreignStatic,
                                      randMode, memberRefp, smtName, classOrPackagep, classp,
                                      initp);
            }
        } else {
            // Variable already written, clean up cloned memberRefp if any
            if (memberRefp) VL_DO_DANGLING(memberRefp->deleteTree(), memberRefp);
            // Delete nodep if it's a global constraint (not deleted yet)
            if (isGlobalConstrained && !nodep->backp()) VL_DO_DANGLING(pushDeletep(nodep), nodep);
        }
        if (m_nestedAccessp) { VL_DO_DANGLING(delete m_nestedAccessp, m_nestedAccessp); }
    }
    // Build popcount expansion: (x & 1) + ((x & 2) >> 1) + ...
    // argp is consumed; caller must clone if reusing.
    AstNodeExpr* buildCountOnesExpansion(FileLine* fl, AstNodeExpr* argp) {
        const V3Number numOne{fl, argp->width(), 1};
        AstNodeExpr* sump = new AstAnd{fl, argp, new AstConst{fl, numOne}};
        sump->user1(true);
        for (int i = 1; i < argp->width(); i++) {
            V3Number numBitMask{fl, argp->width(), 0};
            numBitMask.setBit(i, 1);
            AstAnd* const andp
                = new AstAnd{fl, argp->cloneTreePure(false), new AstConst{fl, numBitMask}};
            andp->user1(true);
            AstShiftR* const shiftp
                = new AstShiftR{fl, andp,
                                new AstConst{fl, AstConst::WidthedValue{}, argp->width(),
                                             static_cast<uint32_t>(i)}};
            shiftp->user1(true);
            sump = new AstAdd{fl, sump, shiftp};
            sump->user1(true);
        }
        return sump;
    }

    void visit(AstCountOnes* nodep) override {
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* const argp = nodep->lhsp()->unlinkFrBack();
        AstNodeExpr* sump = buildCountOnesExpansion(fl, argp);
        sump = adjustWidth(fl, sump, nodep->width(), nodep->dtypep()->numeric());
        sump->user1(true);
        nodep->replaceWith(sump);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        iterate(sump);
    }
    void visit(AstRedXor* nodep) override {
        if (editFormat(nodep)) return;

        // Build popcount expansion: (extract x 1 1) ^ (extract x 2 2) ^ ...
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* const argp = nodep->lhsp()->unlinkFrBack();

        AstNodeExpr* redxorp = new AstSel{fl, argp, 0, 1};
        redxorp->user1(true);
        for (int i = 1; i < argp->width(); i++) {
            AstSel* const selp = new AstSel{fl, argp->cloneTreePure(false), i, 1};
            selp->user1(true);

            redxorp = new AstXor{fl, redxorp, selp};
            redxorp->user1(true);
        }

        nodep->replaceWith(redxorp);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        iterate(redxorp);
    }
    void visit(AstRedAnd* nodep) override {
        if (editFormat(nodep)) return;
        // Convert to (~x == 0)
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* const argp = nodep->lhsp()->unlinkFrBack();
        const V3Number numZero{fl, argp->width(), 0};
        AstNodeExpr* const negp = new AstNot{fl, argp};
        negp->user1(true);
        AstNodeExpr* const eqp = new AstEq{fl, negp, new AstConst{fl, numZero}};
        eqp->user1(true);
        nodep->replaceWith(eqp);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        iterate(eqp);
    }
    void visit(AstRedOr* nodep) override {
        if (editFormat(nodep)) return;
        // Convert to (x != 0)
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* const argp = nodep->lhsp()->unlinkFrBack();
        const V3Number numZero{fl, argp->width(), 0};
        AstNodeExpr* const neqp = new AstNeq{fl, argp, new AstConst{fl, numZero}};
        neqp->user1(true);
        nodep->replaceWith(neqp);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        iterate(neqp);
    }
    void visit(AstOneHot* nodep) override {
        if (editFormat(nodep)) return;
        // $onehot(x) = (x != 0) && ((x & (x-1)) == 0)
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* const argp = nodep->lhsp()->unlinkFrBack();
        const int w = argp->width();

        const V3Number numZero{fl, w, 0};
        AstNeq* const neZerop
            = new AstNeq{fl, argp->cloneTreePure(false), new AstConst{fl, numZero}};
        neZerop->user1(true);

        const V3Number numOne{fl, w, 1};
        AstSub* const subp = new AstSub{fl, argp->cloneTreePure(false), new AstConst{fl, numOne}};
        subp->user1(true);

        AstAnd* const andp = new AstAnd{fl, argp, subp};
        andp->user1(true);

        const V3Number numZero2{fl, w, 0};
        AstEq* const eqZerop = new AstEq{fl, andp, new AstConst{fl, numZero2}};
        eqZerop->user1(true);

        AstLogAnd* const resultp = new AstLogAnd{fl, neZerop, eqZerop};
        resultp->user1(true);

        nodep->replaceWith(resultp);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        iterate(resultp);
    }
    void visit(AstOneHot0* nodep) override {
        if (editFormat(nodep)) return;
        // $onehot0(x) = (x & (x-1)) == 0
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* const argp = nodep->lhsp()->unlinkFrBack();
        const int w = argp->width();

        const V3Number numOne{fl, w, 1};
        AstSub* const subp = new AstSub{fl, argp->cloneTreePure(false), new AstConst{fl, numOne}};
        subp->dtypeFrom(argp);
        subp->user1(true);

        AstAnd* const andp = new AstAnd{fl, argp, subp};
        andp->dtypeFrom(argp);
        andp->user1(true);

        const V3Number numZero{fl, w, 0};
        AstEq* const eqp = new AstEq{fl, andp, new AstConst{fl, numZero}};
        eqp->user1(true);

        nodep->replaceWith(eqp);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        iterate(eqp);
    }
    void visit(AstCountBits* nodep) override {
        if (editFormat(nodep)) return;
        FileLine* const fl = nodep->fileline();

        bool countOnes = false;
        bool countZeros = false;
        for (AstNodeExpr* ctrlp : {nodep->rhsp(), nodep->thsp(), nodep->fhsp()}) {
            const AstConst* const cp = VN_CAST(ctrlp, Const);
            if (!cp) {
                nodep->v3warn(E_UNSUPPORTED,
                              "Unsupported: non-constant control in $countbits inside constraint");
                AstConst* const zerop
                    = new AstConst{fl, AstConst::WidthedValue{}, nodep->width(), 0U};
                nodep->replaceWith(zerop);
                VL_DO_DANGLING(nodep->deleteTree(), nodep);
                return;
            }
            if (cp->num().bitIs1(0) && !countOnes)
                countOnes = true;
            else if (cp->num().bitIs0(0) && !countZeros)
                countZeros = true;
        }

        AstNodeExpr* const argp = nodep->lhsp()->unlinkFrBack();
        const int argWidth = argp->width();
        AstNodeExpr* sump = nullptr;
        if (countOnes && countZeros) {
            // ones + zeros = width for 2-state types
            sump = new AstConst{fl, AstConst::WidthedValue{}, nodep->width(), (uint32_t)argWidth};
            VL_DO_DANGLING(argp->deleteTree(), argp);
        } else if (countOnes) {
            sump = buildCountOnesExpansion(fl, argp);
        } else if (countZeros) {
            // width - countones(x)
            AstNodeExpr* const onesCountp = buildCountOnesExpansion(fl, argp);
            const V3Number widthVal{nodep, onesCountp->width(), (uint32_t)argWidth};
            sump = new AstSub{fl, new AstConst{fl, widthVal}, onesCountp};
            sump->user1(true);
        } else {
            sump = new AstConst{fl, AstConst::WidthedValue{}, nodep->width(), 0U};
            VL_DO_DANGLING(argp->deleteTree(), argp);
        }

        sump = adjustWidth(fl, sump, nodep->width(), nodep->dtypep()->numeric());
        sump->user1(true);

        nodep->replaceWith(sump);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        iterate(sump);
    }
    void visit(AstCLog2* nodep) override {
        if (editFormat(nodep)) return;
        // $clog2(x): ITE chain (x<=1)?0 : (x<=2)?1 : ... : argWidth
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* const argp = nodep->lhsp()->unlinkFrBack();
        const int argWidth = argp->width();
        const int resultWidth = nodep->width();

        AstNodeExpr* resultp
            = new AstConst{fl, AstConst::WidthedValue{}, resultWidth, (uint32_t)argWidth};

        for (int k = argWidth - 1; k >= 0; k--) {
            V3Number threshold{fl, argWidth, 0};
            if (k < 32)
                threshold.setLong(1ULL << k);
            else
                threshold.setBit(k, 1);

            AstLte* const ltep
                = new AstLte{fl, argp->cloneTreePure(false), new AstConst{fl, threshold}};
            ltep->user1(true);

            AstConst* const valuep
                = new AstConst{fl, AstConst::WidthedValue{}, resultWidth, (uint32_t)k};

            resultp = new AstCond{fl, ltep, valuep, resultp};
            resultp->dtypeChgSigned(VSigning::SIGNED);
            resultp->user1(true);
        }

        VL_DO_DANGLING(argp->deleteTree(), argp);
        nodep->replaceWith(resultp);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        iterate(resultp);
    }
    void visit(AstIsUnbounded* nodep) override {
        // Only true for the literal '$' token, never a real expression, so
        // this always folds to false. It has no runtime implementation of
        // its own, so it must be substituted now rather than left for later.
        nodep->v3warn(CONSTRAINTIGN,
                      "Unsupported: $isunbounded() in a constraint, treating as constant");
        AstConst* const zerop = new AstConst{nodep->fileline(), AstConst::BitFalse{}};
        nodep->replaceWith(zerop);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        // So the constant is rendered as an SMT literal like every other
        // folded constant here, instead of being left behind unconverted.
        iterate(zerop);
    }
    void handlePow(AstNodeBiop* nodep) {
        if (AstConst* const exponentp = VN_CAST(nodep->rhsp(), Const)) {
            FileLine* const fl = nodep->fileline();
            AstNodeExpr* const basep = nodep->lhsp();
            const V3Number numOne{nodep, basep->width(), 1};
            AstNodeExpr* powerp = new AstConst{fl, numOne};
            const bool baseSigned = VN_IS(nodep, PowSS) || VN_IS(nodep, PowSU);
            const int32_t exponent = baseSigned ? exponentp->toSInt() : exponentp->toUInt();
            if (exponent > 0) {
                for (int32_t i = 0; i < exponent; i++) {
                    if (baseSigned) {
                        powerp = new AstMulS{fl, powerp, basep->cloneTreePure(false)};
                    } else {
                        powerp = new AstMul{fl, powerp, basep->cloneTreePure(false)};
                    }
                    powerp->user1(true);
                }
            } else if (exponent < 0) {
                // Limit chain of divisions to max 2, because operations are on integers.
                // Two divisions are needed to preserve the sign.
                if (baseSigned) {
                    powerp = new AstDivS{fl, powerp, basep->cloneTreePure(false)};
                    powerp->user1(true);
                    powerp = new AstDivS{fl, powerp, basep->cloneTreePure(false)};
                    powerp->user1(true);
                } else {
                    powerp = new AstDiv{fl, powerp, basep->cloneTreePure(false)};
                    powerp->user1(true);
                }
            }
            nodep->replaceWith(powerp);
            VL_DO_DANGLING(nodep->deleteTree(), nodep);
            iterate(powerp);
        } else if (const AstConst* const basep = VN_CAST(nodep->lhsp(), Const)) {
            if (basep->num().toUInt() == 2) {
                // Non-constant exponent, base == 2: transform to shift-based SMT expression.
                // AstPow/AstPowSU (unsigned exponent): 2**n -> 1<<n
                // AstPowSS/AstPowUS (signed exponent): 2**n -> n>=0 ? 1<<n : 0
                // IEEE 1800-2023 ss11.4.3: integer base with negative exponent gives 0,
                // which ShiftL cannot represent; use SMT ite (AstCond -> bvsge + bvshl).
                FileLine* const fl = nodep->fileline();
                AstNodeExpr* const rhsp = nodep->rhsp()->unlinkFrBack();
                const int width = nodep->width();
                const bool rhsDependent = rhsp->user1();
                AstConst* const onep = new AstConst{fl, AstConst::WidthedValue{}, width, 1};
                AstShiftL* const shiftp = new AstShiftL{fl, onep, rhsp, width};
                shiftp->dtypeFrom(nodep);
                shiftp->user1(rhsDependent);
                AstNodeExpr* resultp = shiftp;
                if (VN_IS(nodep, PowSS) || VN_IS(nodep, PowUS)) {
                    // Signed exponent: guard 1<<n with n>=0 check
                    AstNodeExpr* const nClonep = rhsp->cloneTreePure(false);
                    nClonep->user1(rhsDependent);
                    AstConst* const zeroNp
                        = new AstConst{fl, AstConst::WidthedValue{}, rhsp->width(), 0};
                    AstGteS* const condp = new AstGteS{fl, nClonep, zeroNp};
                    condp->user1(rhsDependent);
                    AstConst* const zeroRp = new AstConst{fl, AstConst::WidthedValue{}, width, 0};
                    resultp = new AstCond{fl, condp, shiftp, zeroRp};
                    resultp->dtypeFrom(nodep);
                    resultp->user1(nodep->user1());
                }
                nodep->replaceWith(resultp);
                VL_DO_DANGLING(nodep->deleteTree(), nodep);
                iterate(resultp);
            } else if (!expandNarrowPow(nodep)) {
                nodep->v3warn(CONSTRAINTIGN,
                              "Unsupported: Power (**) expression with non-2 base in constraint");
            }
        } else if (!expandNarrowPow(nodep)) {
            nodep->v3warn(
                CONSTRAINTIGN,
                "Unsupported: Power (**) expression with non-constant exponent in constraint");
        }
    }
    // Select the power for each value of a narrow exponent (IEEE 1800-2023 11.4.3)
    bool expandNarrowPow(AstNodeBiop* nodep) {
        if (editFormat(nodep)) return true;
        const int expWidth = nodep->rhsp()->width();
        const bool signedExp = VN_IS(nodep, PowSS) || VN_IS(nodep, PowUS);
        const int valueBits = signedExp ? expWidth - 1 : expWidth;
        if (valueBits * nodep->width() > MAX_POW_PRODUCT_BITS) return false;
        const auto bv = [](uint32_t value, int width) {
            return "(_ bv" + std::to_string(value) + " " + std::to_string(width) + ")";
        };
        const std::string one = bv(1, nodep->width());
        const std::string zero = bv(0, nodep->width());
        std::string smtExpr = "(let ((__Vpow_b %l) (__Vpow_e %r)) ";
        if (signedExp) smtExpr += "(ite (bvsge __Vpow_e " + bv(0, expWidth) + ") ";
        // Square and multiply: the base squared once per exponent bit
        std::string product = one;
        for (int i = 0; i < valueBits; ++i) {
            const std::string power = "__Vpow_p" + std::to_string(i);
            const std::string prev = "__Vpow_p" + std::to_string(i - 1);
            smtExpr += "(let ((" + power + " "
                       + (i ? "(bvmul " + prev + " " + prev + ")" : std::string{"__Vpow_b"})
                       + ")) ";
            product = "(bvmul " + product + " (ite (= ((_ extract " + std::to_string(i) + " "
                      + std::to_string(i) + ") __Vpow_e) #b1) " + power + " " + one + "))";
        }
        smtExpr += product + std::string(valueBits, ')');
        if (signedExp) {
            std::string negExpr = zero;
            if (VN_IS(nodep, PowSS)) {
                const std::string minusOne = "(bvnot " + zero + ")";
                negExpr = "(ite (= __Vpow_b " + minusOne
                          + ") (ite (= ((_ extract 0 0) __Vpow_e) #b1) " + minusOne + " " + one
                          + ") " + zero + ")";
            }
            smtExpr += " (ite (= __Vpow_b " + one + ") " + one + " " + negExpr + "))";
        }
        editSMT(nodep, nodep->lhsp(), nodep->rhsp(), nullptr, smtExpr + ")");
        return true;
    }
    void visit(AstPow* nodep) override { handlePow(nodep); }
    void visit(AstPowSS* nodep) override { handlePow(nodep); }
    void visit(AstPowSU* nodep) override { handlePow(nodep); }
    void visit(AstPowUS* nodep) override { handlePow(nodep); }
    // SMT-LIB2 shift operations (bvshl/bvlshr/bvashr) require both operands
    // to have the same bitvector width. Extend the narrower operand, then
    // truncate the result if the value was widened. Never truncate the shift
    // amount, as large shifts must still shift out all of the original bits.
    void handleShift(AstNodeBiop* nodep) {
        if (editFormat(nodep)) return;
        const int lhsWidth = nodep->lhsp()->width();
        const int rhsWidth = nodep->rhsp()->width();
        if (rhsWidth < lhsWidth) {
            FileLine* const fl = nodep->fileline();
            AstNodeExpr* const rhsp = nodep->rhsp()->unlinkFrBack();
            AstExtend* const extendp = new AstExtend{fl, rhsp, lhsWidth};
            // Always visit the wrapper: a rand MemberRef can have user1 unset until its
            // own visitor translates it. Copying that flag would format the entire
            // extension from the pre-randomize value. Non-rand children are still
            // formatted as constants by their own visitors.
            extendp->user1(true);
            nodep->rhsp(extendp);
        } else if (rhsWidth > lhsWidth) {
            FileLine* const fl = nodep->fileline();
            AstNodeDType* const dtypep = nodep->dtypep();
            AstNodeExpr* const lhsp = nodep->lhsp()->unlinkFrBack();
            AstNodeExpr* const extendp
                = VN_IS(nodep, ShiftRS)
                      ? static_cast<AstNodeExpr*>(new AstExtendS{fl, lhsp, rhsWidth})
                      : static_cast<AstNodeExpr*>(new AstExtend{fl, lhsp, rhsWidth});
            // Likewise, visit the extension instead of prematurely formatting rand
            // member selections as constants.
            extendp->user1(true);
            nodep->lhsp(extendp);
            nodep->dtypeSetLogicSized(rhsWidth, dtypep->numeric());
            VNRelinker relinker;
            nodep->unlinkFrBack(&relinker);
            AstSel* const selp = new AstSel{fl, nodep, 0, lhsWidth};
            selp->dtypep(dtypep);
            selp->user1(nodep->user1());
            relinker.relink(selp);
            iterate(selp);
            return;
        }
        editSMT(nodep, nodep->lhsp(), nodep->rhsp());
    }
    void visit(AstShiftL* nodep) override { handleShift(nodep); }
    void visit(AstShiftR* nodep) override { handleShift(nodep); }
    void visit(AstShiftRS* nodep) override { handleShift(nodep); }
    void visit(AstNodeBiop* nodep) override {
        if (editFormat(nodep)) return;
        editSMT(nodep, nodep->lhsp(), nodep->rhsp());
    }
    // Unpacked array of integral or packed elements
    static bool isElementwiseDType(const AstNodeDType* dtypep) {
        if (!VN_IS(dtypep->skipRefp(), UnpackArrayDType)) return false;
        while (const AstUnpackArrayDType* const adtypep
               = VN_CAST(dtypep->skipRefToEnump(), UnpackArrayDType)) {
            dtypep = adtypep->subDTypep();
        }
        return dtypep->skipRefToEnump()->isIntegralOrPacked();
    }
    // rand_mode cannot change it. rand_mode of a whole object marks only the class of the handle.
    bool isModeFixed(const AstVar* varp) const {
        if (RandomizeMode{.asUQuad = varp->user1()}.usesMode) return false;
        AstClass* const classp = varp->isRand() ? VN_AS(varp->user2p(), Class) : nullptr;
        if (!classp || !classp->extendsp()) return true;
        return !RandModeVars::randModeVarp(classp) && !findStaticRandModeVarMember(classp);
    }
    // Whether each element of 'varp' is solved or a constant as its rand_mode says: rand_mode
    // cannot make it state, or it has its own instance gate, which clears 'fixed'
    bool hasElementModes(const AstVar* varp, bool& fixed) const {
        if (isModeFixed(varp)) return true;
        fixed = false;
        return RandomizeMode{.asUQuad = varp->user1()}.usesMode && !varp->lifetime().isStatic();
    }
    // An array operand, possibly direction-converted, that is read again for each element: a
    // variable, or a row at a constant index inside its array, struct member or object member of
    // one. 'fixed' is cleared when rand_mode can make one of them state at run time.
    bool isElementwiseOperand(const AstNodeExpr* exprp, bool& fixed) const {
        if (const AstCvtUnpackToUnpack* const cvtp = VN_CAST(exprp, CvtUnpackToUnpack)) {
            exprp = cvtp->fromp();
        }
        // Solved enum parts of elements would get no enum range
        if (!isElementwiseDType(exprp->dtypep())
            || (exprp->user1() && SmtUtil::dtypeContainsEnum(exprp->dtypep()))) {
            return false;
        }
        while (true) {
            if (const AstVarRef* const refp = VN_CAST(exprp, VarRef)) {
                return hasElementModes(refp->varp(), fixed);
            } else if (const AstMemberRef* const memberRefp = VN_CAST(exprp, MemberRef)) {
                if (!hasElementModes(memberRefp->varp(), fixed)) return false;
                exprp = memberRefp->fromp();
            } else if (const AstStructSel* const structSelp = VN_CAST(exprp, StructSel)) {
                exprp = structSelp->fromp();
            } else if (const AstArraySel* const selp = VN_CAST(exprp, ArraySel)) {
                const AstConst* const constp = VN_CAST(selp->bitp(), Const);
                const uint32_t elements = static_cast<uint32_t>(
                    VN_AS(selp->fromp()->dtypep()->skipRefp(), UnpackArrayDType)->elementsConst());
                if (!constp || !constp->num().isLt(V3Number{&constp->num(), 32, elements})) {
                    return false;
                }
                exprp = selp->fromp();
            } else {
                return false;
            }
        }
    }
    // Select of an element of an array operand by its offset from the low index
    static AstNodeExpr* newElementSelp(FileLine* fl, AstNodeExpr* fromp, AstNodeExpr* offsetp) {
        AstArraySel* const selp = new AstArraySel{fl, fromp, offsetp};
        selp->user1(fromp->user1());
        return selp;
    }
    // Text of an array compare: the compares of its corresponding elements (IEEE 1800-2023 7.6),
    // joined at run time by bvand for '==' and by bvor for '!='
    AstSFormatF* newElementComparesp(const AstNodeBiop* cmpp) {
        FileLine* const fl = cmpp->fileline();
        const bool isEq = VN_IS(cmpp, Eq);
        AstNodeExpr* lhsp = cmpp->lhsp()->cloneTreePure(false);
        AstNodeExpr* rhsp = cmpp->rhsp();
        if (const AstCvtUnpackToUnpack* const cvtp = VN_CAST(rhsp, CvtUnpackToUnpack)) {
            rhsp = cvtp->fromp();
        }
        rhsp = rhsp->cloneTreePure(false);
        AstForeachHeader* const headerp
            = new AstForeachHeader{fl, lhsp->cloneTreePure(false), nullptr};
        // Per dimension, the right operand's element is at the same offset, or at the mirrored one
        // when its direction differs
        while (const AstUnpackArrayDType* const ldtypep
               = VN_CAST(lhsp->dtypep()->skipRefp(), UnpackArrayDType)) {
            const AstUnpackArrayDType* const rdtypep
                = VN_AS(rhsp->dtypep()->skipRefp(), UnpackArrayDType);
            // Driven by the loop, which is lowered after undriven variables are checked
            FileLine* const varFlp = new FileLine{fl};
            varFlp->warnOff(V3ErrorCode::UNDRIVEN, true);
            AstVar* const loopVarp = new AstVar{
                varFlp, VVarType::BLOCKTEMP, m_uniqueNames.get("__Vcmp"), headerp->findIntDType()};
            headerp->addElementsp(loopVarp);
            const auto newIntp = [&](int value) {
                AstConst* const constp
                    = new AstConst{fl, AstConst::WidthedValue{}, 32, static_cast<uint32_t>(value)};
                constp->dtypeFrom(loopVarp);
                return constp;
            };
            AstNodeExpr* const offsetp = new AstSub{fl, new AstVarRef{fl, loopVarp, VAccess::READ},
                                                    newIntp(ldtypep->lo())};
            offsetp->dtypeFrom(loopVarp);
            AstNodeExpr* rOffsetp = offsetp->cloneTreePure(false);
            if (ldtypep->declRange().ascending() != rdtypep->declRange().ascending()) {
                rOffsetp = new AstSub{fl, newIntp(ldtypep->elementsConst() - 1), rOffsetp};
                rOffsetp->dtypeFrom(loopVarp);
            }
            lhsp = newElementSelp(fl, lhsp, offsetp);
            rhsp = newElementSelp(fl, rhsp, rOffsetp);
        }
        AstNodeExpr* const elemCmpp = isEq ? static_cast<AstNodeExpr*>(new AstEq{fl, lhsp, rhsp})
                                           : new AstNeq{fl, lhsp, rhsp};
        elemCmpp->dtypeSetBit();
        elemCmpp->user1(true);
        AstVar* const textVarp = newTextVarp(headerp);
        AstNodeExpr* const termp = VN_AS(iterateSubtreeReturnEdits(elemCmpp), NodeExpr);
        return newTextBuildp(
            fl, textVarp, "", new AstForeach{fl, headerp, newTermAppendp(fl, textVarp, termp)},
            newTextApplyp(fl, textVarp, isEq ? "bvand" : "bvor", isEq ? "#b1" : "#b0"));
    }
    // IEEE 1800-2023 7.6: unpacked arrays compare only declared elements, as solver arrays do only
    // for a positive '==' in one direction of two solved arrays; an array rand_mode can make state
    // has an element value only
    bool isElementwiseCompare(const AstNodeBiop* nodep, bool positive) const {
        const AstNodeExpr* const lhsp = nodep->lhsp();
        const AstNodeExpr* const rhsp = nodep->rhsp();
        bool fixed = true;
        if (!isElementwiseOperand(lhsp, fixed) || !isElementwiseOperand(rhsp, fixed)) return false;
        // Only the right operand of a compare is converted to the other's dimension order
        return !fixed || !positive || !VN_IS(nodep, Eq) || !lhsp->user1() || !rhsp->user1()
               || VN_IS(rhsp, CvtUnpackToUnpack);
    }
    // Replace a node by the text of the compares of the elements of an array compare
    void unrollCompare(AstNodeExpr* oldp, const AstNodeBiop* cmpp) {
        AstSFormatF* const newp = newElementComparesp(cmpp);
        oldp->replaceWith(newp);
        VL_DO_DANGLING(pushDeletep(oldp), oldp);
    }
    void visitArrayEqNeq(AstNodeBiop* nodep) {
        if (editFormat(nodep)) return;
        if (!isElementwiseCompare(nodep, m_positives.count(nodep))) {
            editSMT(nodep, nodep->lhsp(), nodep->rhsp());
        } else if (m_softWholesp) {
            AstNodeBiop* const copyp = nodep->cloneTreePure(false);
            m_softWholesp->emplace_back(editSMT(nodep, nodep->lhsp(), nodep->rhsp()), copyp);
        } else {
            unrollCompare(nodep, nodep);
        }
    }
    void visit(AstEq* nodep) override { visitArrayEqNeq(nodep); }
    void visit(AstNeq* nodep) override { visitArrayEqNeq(nodep); }
    void visit(AstNodeUniop* nodep) override {
        if (editFormat(nodep)) return;
        editSMT(nodep, nodep->lhsp());
    }
    void visit(AstNodeTriop* nodep) override {
        if (editFormat(nodep)) return;
        editSMT(nodep, nodep->lhsp(), nodep->rhsp(), nodep->thsp());
    }
    void visit(AstCond* nodep) override {
        if (editFormat(nodep)) return;
        if (!nodep->condp()->user1()) {
            // Do not burden the solver if cond computable: (cond ? "then" : "else")
            m_pathGuards.push_back({nodep->condp(), false, true});
            iterate(nodep->thenp());
            m_pathGuards.back().negate = true;
            iterate(nodep->elsep());
            m_pathGuards.pop_back();
            UASSERT_OBJ(
                nodep->thenp()->isString() && nodep->elsep()->isString(), nodep,
                "Branches of conditional expression in constraint not converted to strings");
            nodep->dtypeSetString();
            return;
        }
        // Fall back to "(ite cond then else)"
        visit(static_cast<AstNodeTriop*>(nodep));
    }
    void visit(AstReplicate* nodep) override {
        // Biop, but RHS is harmful
        if (editFormat(nodep)) return;
        editSMT(nodep, nodep->srcp());
    }
    void visit(AstCvtUnpackToUnpack* nodep) override {
        if (editFormat(nodep)) return;
        nodep->v3warn(E_UNSUPPORTED,
                      "Unsupported: Unpacked array converted to the opposite range direction in "
                      "constraint.");
        nodep->replaceWith(new AstConst{nodep->fileline(), AstConst::String{}, ""});
        VL_DO_DANGLING(pushDeletep(nodep), nodep);
    }
    // A random variable whose solver text is its value: an argument of std::randomize(), or of a
    // class, a variable that is not randc or static, which a call either solves or keeps as it is
    // (rand_mode, an argument list, or a non-rand variable named in one)
    bool exactVariable(const AstVar* varp) const {
        if (!m_classp) return varp->isStdRandomizeArg();
        return !varp->rand().isRandC() && !varp->lifetime().isStatic();
    }
    // Whether a select position is the bit offset itself, made of state and such
    // unsigned variables by operations whose solver text gives their exact value. A truncation,
    // a sign extension or a subtraction, as the rebasing of a range or -: adds, can wrap.
    bool exactPosition(const AstNodeExpr* nodep) const {
        if (!nodep->user1()) return true;
        if (nodep->isSigned()) return false;
        if (const AstNodeVarRef* const refp = VN_CAST(nodep, NodeVarRef)) {
            UASSERT_OBJ(refp->dtypep()->skipRefp()->isIntegralOrPacked(), refp,
                        "Select position of non-integral type");
            return exactVariable(refp->varp());
        }
        if (const AstNodeBiop* const biopp = VN_CAST(nodep, NodeBiop)) {
            if (VN_IS(nodep, Add) || VN_IS(nodep, Mul)) {
                return exactPosition(biopp->lhsp()) && exactPosition(biopp->rhsp());
            }
            if (VN_IS(nodep, ShiftL) || VN_IS(nodep, ShiftR)) {
                return VN_IS(biopp->rhsp(), Const) && exactPosition(biopp->lhsp());
            }
        }
        if (const AstExtend* const extendp = VN_CAST(nodep, Extend)) {
            return exactPosition(extendp->lhsp());
        }
        if (const AstSel* const selp = VN_CAST(nodep, Sel)) {
            return selp->declRange().ranged() && VN_IS(selp->lsbp(), Const)
                   && exactPosition(selp->fromp());
        }
        if (const AstArraySel* const selp = VN_CAST(nodep, ArraySel)) {
            // An element of a fixed-size random array at a constant index, or a reduction item in
            // a class constraint
            const AstNodeVarRef* const arrayRefp = VN_CAST(selp->fromp(), NodeVarRef);
            const AstUnpackArrayDType* const adtypep
                = arrayRefp ? VN_CAST(arrayRefp->dtypep()->skipRefp(), UnpackArrayDType) : nullptr;
            if (!adtypep || !exactVariable(arrayRefp->varp())) return false;
            UASSERT_OBJ(adtypep->subDTypep()->skipRefp()->isIntegralOrPacked(), selp,
                        "Select position of non-integral type");
            if (const AstConst* const constp = VN_CAST(selp->bitp(), Const)) {
                return constp->toUQuad() < static_cast<uint64_t>(adtypep->elementsConst());
            }
            const AstNodeVarRef* const idxRefp = VN_CAST(selp->bitp(), NodeVarRef);
            return m_classp && idxRefp && idxRefp->varp() == m_reduceIdxp
                   && arrayRefp->varp() == m_reduceArrayp;
        }
        return false;
    }
    // Whether arrays of the class have sizes solved before their elements
    bool sizeConstrained() const {
        bool found = false;
        m_classp->foreachMember(
            [&](AstClass*, AstVar* varp) { found |= varp->user4p() != nullptr; });
        return found;
    }

    void visit(AstSel* nodep) override {
        if (editFormat(nodep)) return;
        // Keeps substring matching where the solver text of a random position is not exact
        if (nodep->lsbp()->user1()) m_constraintMatchByText = true;
        VL_RESTORER(m_inRandSel);
        if (nodep->lsbp()->user1()) m_inRandSel = true;
        VNRelinker handle;
        FileLine* const fl = nodep->fileline();
        const VNumRange& range = nodep->declRange();
        if (nodep->lsbp()->user1() && !range.ascending() && !range.lo() && !m_inSoft
            && exactPosition(nodep->lsbp()) && (!m_classp || !sizeConstrained())) {
            // Extract bounds are constants: shift by the solved position, bits past the end read 0
            AstNodeExpr* const fromp = nodep->fromp()->unlinkFrBack();
            AstShiftR* const shiftp
                = new AstShiftR{fl, fromp, nodep->lsbp()->unlinkFrBack(), fromp->width()};
            shiftp->user1(true);
            nodep->fromp(shiftp);
            nodep->lsbp(new AstConst{fl, 0});
        }
        AstNodeExpr* const msbp = new AstSFormatF{
            fl, "%1d", false,
            new AstAdd{fl, nodep->lsbp()->cloneTreePure(false),
                       new AstConst{fl, static_cast<uint32_t>(nodep->widthConst() - 1)}}};
        AstNodeExpr* const lsbp
            = new AstSFormatF{fl, "%1d", false, nodep->lsbp()->unlinkFrBack(&handle)};
        handle.relink(lsbp);

        editSMT(nodep, nodep->fromp(), lsbp, msbp);
    }
    void visit(AstStructSel* nodep) override {
        if (editFormat(nodep)) return;
        const bool outermost = !m_deferRandModeHoist;
        AstNodeExpr* const origp = outermost ? nodep->cloneTree(false) : nullptr;
        VL_RESTORER(m_structSel);
        m_structSel = true;
        AstNodeUOrStructDType* const structp = nodep->memberp()->parentp();
        if (VN_IS(structp, StructDType)) {
            AstNodeExpr* const fromp = nodep->fromp();
            // The directly-referenced member must reach the solver even when it carries no rand
            // qualifier (the constraint refers to it)
            nodep->memberp()->markConstrainedRand(true);
            if (isRandQualifiedPath(fromp)) {
                markStructConstrainedRandRecurse(fromp->dtypep());
            } else {
                structp->markConstrainedRand(true);
            }
        }
        // Mark Random for structArray
        if (VN_IS(nodep->fromp(), ArraySel) || VN_IS(nodep->fromp(), DynArraySel)
            || VN_IS(nodep->fromp(), QueueSel)) {
            AstNodeExpr* const fromp = VN_AS(nodep->fromp(), NodeSel)->fromp();
            if (isRandQualifiedPath(fromp)) {
                markStructConstrainedRandRecurse(fromp->dtypep()->skipRefp()->subDTypep());
            } else {
                structp->markConstrainedRand(true);
            }
        }
        {
            VL_RESTORER(m_deferRandModeHoist);
            m_deferRandModeHoist = true;
            iterateChildren(nodep);
        }
        FileLine* const fl = nodep->fileline();
        AstSFormatF* newp = nullptr;
        AstNodeExpr* fromp = nodep->fromp();
        if (const AstCond* const modeCondp = VN_CAST(fromp, Cond)) {
            nodep->v3warn(E_UNSUPPORTED, "Unsupported: constraint on a member of an unpacked"
                                         " struct whose 'rand_mode()' is used");
            fromp = modeCondp->thenp();
        }
        const AstSFormatF* const frompFmtp = VN_AS(fromp, SFormatF);
        if (frompFmtp->name().rfind("%s.%s", 0) == 0) {
            // Array element name, possibly already extended by an outer struct member
            newp = new AstSFormatF{fl, frompFmtp->name() + "." + nodep->name(), false,
                                   frompFmtp->exprsp()->cloneTreePure(true)};
            if (newp->exprsp()->nextp()->name().rfind("#x", 0) == 0)
                newp->exprsp()->nextp()->name("%x");  //  for #x%x to %x
        } else {
            newp = new AstSFormatF{fl, frompFmtp->name() + "." + nodep->name(), false, nullptr};
            newp->solverIndex(frompFmtp->solverIndex());
        }
        nodep->replaceWith(newp);
        VL_DO_DANGLING(pushDeletep(nodep), nodep);
        if (origp && !hoistRandModeOverSelectAndMember(newp, origp)) {
            VL_DO_DANGLING(pushDeletep(origp), origp);
        }
    }
    // Format of an array index or key in SMT names, normalized to standard bit widths
    static std::string keyHexFormat(const AstNodeDType* const keyDtp) {
        if (!keyDtp->isIntegralOrPacked()) return "%32x";  // String key
        const int width = keyDtp->width();
        if (width <= 8) return "%2x";
        if (width <= 16) return "%4x";
        return "%" + std::to_string(VL_WORDS_I(width) * 8) + "x";
    }
    void addStringNamePart(AstNodeExpr* const indexp, const std::string& fmt = "%32x") {
        if (m_nestedAccessp) {
            AstNodeExpr* const bitp = indexp->cloneTreePure(false);
            AstNodeExpr* const bitFormatp = new AstSFormatF{bitp->fileline(), fmt, false, bitp};
            AstSFormatF* const herep
                = new AstSFormatF{indexp->fileline(), "%s.%s", false, bitFormatp};
            m_nestedAccessp->addVarNamePart(herep, indexp->name());
        }
    }
    void visit(AstAssocSel* nodep) override {
        if (editFormat(nodep)) return;
        FileLine* const fl = nodep->fileline();
        // Keep a pre-edit clone for the rand_mode hoist below.
        AstNodeExpr* const origp = nodep->cloneTree(false);
        AstNodeExpr* const bitp = nodep->bitp();
        const AstNodeDType* const keyDtp = bitp->dtypep()->skipRefp();
        const bool keyIsPackedString = VN_IS(bitp, CvtPackString);
        const bool keyIsString = !keyIsPackedString && keyDtp->isString();
        const bool keyIsIntegral = keyDtp->isIntegralOrPacked();
        const bool elemMemberRef = VN_IS(nodep->backp(), MemberRef);
        AstAssocArrayDType* const assocDtp
            = VN_AS(nodep->fromp()->dtypep()->skipRefp(), AssocArrayDType);
        if (VN_IS(assocDtp->subDTypep()->skipRefp(), ClassRefDType)
            && (keyIsString || keyIsPackedString || keyIsIntegral) && !elemMemberRef) {
            VNRelinker relinker;
            nodep->unlinkFrBack(&relinker);
            AstCExpr* const handlep = new AstCExpr{fl, ""};
            handlep->add(nodep);
            handlep->add(".operator->()");
            handlep->dtypep(nodep->findUInt64DType());
            relinker.relink(getConstFormat(new AstCCast{fl, handlep, 64}));
            VL_DO_DANGLING(origp->deleteTree(), origp);
            return;
        }
        AstSFormatF* newp = nullptr;
        if (keyIsString) {
            addStringNamePart(bitp);
            VNRelinker handle;
            AstNodeExpr* const idxp = new AstSFormatF{fl, (m_structSel ? "%32x" : "#x%32x"), false,
                                                      nodep->bitp()->unlinkFrBack(&handle)};
            handle.relink(idxp);
            newp = editSMT(nodep, nodep->fromp(), idxp);
        } else if (keyIsPackedString) {
            AstCvtPackString* const stringp = VN_AS(nodep->bitp(), CvtPackString);
            const size_t stringSize = VN_AS(stringp->lhsp(), Const)->width();
            if (stringSize > 128) {
                stringp->v3warn(
                    CONSTRAINTIGN,
                    "Unsupported: Constrained randomization of associative array keys of "
                        << stringSize << "bits, limit is 128 bits");
            }
            addStringNamePart(nodep->bitp());
            VNRelinker handle;
            AstNodeExpr* const idxp = new AstSFormatF{fl, (m_structSel ? "%32x" : "#x%32x"), false,
                                                      stringp->lhsp()->unlinkFrBack(&handle)};
            handle.relink(idxp);
            newp = editSMT(nodep, nodep->fromp(), idxp);
        } else {
            if (keyIsIntegral) {
                const std::string fmt = (m_structSel ? "" : "#x") + keyHexFormat(keyDtp);
                if (m_nestedAccessp) addStringNamePart(nodep->bitp(), fmt);
                VNRelinker handle;
                AstNodeExpr* const idxp
                    = new AstSFormatF{fl, fmt, false, nodep->bitp()->unlinkFrBack(&handle)};
                handle.relink(idxp);
                newp = editSMT(nodep, nodep->fromp(), idxp);
            } else {
                nodep->bitp()->v3error(
                    "Illegal non-integral expression or subexpression in random constraint."
                    " (IEEE 1800-2023 18.3)");
                if (m_nestedAccessp) m_nestedAccessp->error();
            }
        }
        if (newp && m_structSel && newp->name() == "(select %s %s)") { newp->name("%s.%s"); }
        if (!newp || !hoistRandModeOverSelectAndMember(newp, origp)) {
            VL_DO_DANGLING(origp->deleteTree(), origp);
        }
    }
    static bool isPlainStruct(const AstNodeUOrStructDType* sdtypep) {
        if (sdtypep->packed()) return false;
        for (const AstMemberDType* memberp = sdtypep->membersp(); memberp;
             memberp = VN_AS(memberp->nextp(), MemberDType)) {
            if (!memberp->rand().isRand() || memberp->rand().isRandC()) return false;
            const AstNodeDType* const subp = memberp->subDTypep()->skipRefToEnump();
            if (const AstNodeUOrStructDType* const subStructp
                = VN_CAST(subp, NodeUOrStructDType)) {
                if (!isPlainStruct(subStructp)) return false;
            } else if (!VN_IS(subp, BasicDType)) {
                return false;
            }
        }
        return true;
    }
    // Struct under the fixed dimensions of a variable, if they hold no more elements than
    // --constraint-array-limit
    static const AstNodeUOrStructDType* fixedStructp(const AstNodeDType* dtypep) {
        uint64_t elements = 1;
        dtypep = dtypep->skipRefp();
        while (const AstUnpackArrayDType* const adtypep = VN_CAST(dtypep, UnpackArrayDType)) {
            elements *= adtypep->elementsConst();
            if (elements > static_cast<uint64_t>(v3Global.opt.constraintArrayLimit())) {
                return nullptr;
            }
            dtypep = adtypep->subDTypep()->skipRefp();
        }
        return VN_CAST(dtypep, NodeUOrStructDType);
    }
    // Whether the index is the loop variable of a foreach or reduction walking this dimension
    bool walksDimension(const AstArraySel* nodep, const AstNodeExpr* indexp) const {
        int dim = 0;
        const AstNodeExpr* fromp = nodep->fromp();
        while (const AstArraySel* const selp = VN_CAST(fromp, ArraySel)) {
            fromp = selp->fromp();
            ++dim;
        }
        const AstNodeVarRef* const arrayRefp = VN_AS(fromp, NodeVarRef);
        // The index truncated to the width that addresses the dimension is the index itself
        const AstSel* const truncp = VN_CAST(indexp, Sel);
        const AstConst* const lsbp = truncp ? VN_CAST(truncp->lsbp(), Const) : nullptr;
        if (lsbp && lsbp->isZero()) indexp = truncp->fromp();
        const AstNodeVarRef* const idxRefp = VN_CAST(indexp, NodeVarRef);
        if (!idxRefp) return false;
        if (idxRefp->varp() == m_reduceItemVarp) return dim == 0;
        const auto it = m_foreachDims.find(idxRefp->varp());
        return it != m_foreachDims.end() && it->second.first == arrayRefp->varp()
               && it->second.second == dim;
    }
    // The runtime names fixed-size struct array elements with an index of this width
    AstNodeExpr* newStructIndexp(AstArraySel* nodep, AstNodeExpr* indexp) const {
        const AstNodeVarRef* const baseRefp = VN_CAST(nodep->baseFromp(true), NodeVarRef);
        if (!baseRefp || baseRefp->varp()->rand().isRandC()
            || baseRefp->varp()->lifetime().isStatic()) {
            return indexp;
        }
        const AstNodeUOrStructDType* const rootp = fixedStructp(baseRefp->varp()->dtypep());
        const AstUnpackArrayDType* const adtypep
            = VN_AS(nodep->fromp()->dtypep()->skipRefp(), UnpackArrayDType);
        if (!rootp || !isPlainStruct(rootp) || adtypep->lo() != 0
            || !walksDimension(nodep, indexp)) {
            return indexp;
        }
        const uint32_t elements = adtypep->elementsConst();
        const int addrBits = elements <= 1 ? 0 : V3Number::log2b(elements - 1) + 1;
        const int width = 1 << (addrBits == 0 ? 0 : V3Number::log2b(addrBits) + 1);
        return adjustWidth(indexp->fileline(), indexp, width, VSigning::UNSIGNED);
    }
    void renameArrayExpr(AstSFormatF* const newp) const {
        if (m_structSel) {
            newp->name("%s.%s");
            newp->exprsp()->nextp()->name("%x");
        }
    }
    // Fixed array of two-state elements, whose element at an invalid index is zero
    static const AstUnpackArrayDType* rangeCheckedDTypep(const AstArraySel* nodep) {
        const AstUnpackArrayDType* const adtypep
            = VN_AS(nodep->fromp()->dtypep()->skipRefp(), UnpackArrayDType);
        const AstNodeDType* const subDTypep = adtypep->subDTypep()->skipRefp();
        return subDTypep->isIntegralOrPacked() && !subDTypep->isFourstate() ? adtypep : nullptr;
    }
    // Operand of an extension that keeps its value
    static AstNodeExpr* withoutExtend(AstNodeExpr* nodep) {
        if ((VN_IS(nodep, Extend) || VN_IS(nodep, ExtendS))
            && VN_AS(nodep, NodeUniop)->lhsp()->isSigned() == VN_IS(nodep, ExtendS)) {
            return VN_AS(nodep, NodeUniop)->lhsp();
        }
        return nodep;
    }
    // The index before its truncation and rebasing; nullptr when the rebase is not of a variable
    static AstNodeExpr* indexAsWrittenp(const AstArraySel* nodep, int lo) {
        AstNodeExpr* indexp = nodep->bitp();
        if (const AstSel* const truncp = VN_CAST(indexp, Sel)) {
            if (truncp->indexTrunc()) indexp = truncp->fromp();
        }
        indexp = withoutExtend(indexp);
        if (!lo) return indexp;
        const AstNodeBiop* const rebasep = VN_CAST(indexp, NodeBiop);
        const AstConst* const constp = rebasep ? VN_CAST(rebasep->rhsp(), Const) : nullptr;
        if (!constp || !(VN_IS(rebasep, Sub) || VN_IS(rebasep, Add))
            || constp->toSInt() != (VN_IS(rebasep, Sub) ? lo : -lo)) {
            return nullptr;
        }
        AstNodeExpr* const basep = withoutExtend(rebasep->lhsp());
        return VN_IS(basep, NodeVarRef) || VN_IS(basep, MemberRef) ? basep : nullptr;
    }
    static bool mayBeInvalid(const AstNodeExpr* indexp, const AstUnpackArrayDType* adtypep) {
        return adtypep->lo() || indexp->isSigned()
               || indexp->width() > V3Number::log2b(adtypep->elementsConst());
    }
    // Index as written, widened so that it cannot wrap, minus the array's low bound
    static AstNodeExpr* newRebasedIndexp(AstNodeExpr* const indexp, const int lo) {
        FileLine* const fl = indexp->fileline();
        const int posWidth = std::max(indexp->width(), 32) + 1;
        AstNodeExpr* posp = indexp->isSigned()
                                ? static_cast<AstNodeExpr*>(new AstExtendS{fl, indexp, posWidth})
                                : new AstExtend{fl, indexp, posWidth};
        posp->user1(true);
        if (lo) {
            AstConst* const offsetp = new AstConst{fl, AstConst::WidthedValue{}, posWidth,
                                                   static_cast<uint32_t>(lo > 0 ? lo : -lo)};
            AstNodeExpr* const rebasep
                = lo > 0 ? static_cast<AstNodeExpr*>(new AstSub{fl, posp, offsetp})
                         : new AstAdd{fl, posp, offsetp};
            rebasep->dtypeFrom(posp);
            rebasep->user1(true);
            posp = rebasep;
        }
        return posp;
    }
    // Whether a rebased index selects an element of the array
    static AstNodeExpr* newInArrayp(AstNodeExpr* const posp,
                                    const AstUnpackArrayDType* const adtypep) {
        AstLt* const validp
            = new AstLt{posp->fileline(), posp,
                        new AstConst{posp->fileline(), AstConst::WidthedValue{}, posp->width(),
                                     static_cast<uint32_t>(adtypep->elementsConst())}};
        validp->user1(true);
        return validp;
    }
    // Read an element at an index checked against the array's range, zero outside it
    // (IEEE 1800-2023 7.4.6)
    void selectInRange(AstArraySel* nodep, AstNodeExpr* indexp,
                       const AstUnpackArrayDType* adtypep) {
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* const oldp = nodep->bitp()->unlinkFrBack();
        if (indexp != oldp) {
            indexp->unlinkFrBack();
            VL_DO_DANGLING(pushDeletep(oldp), oldp);
        }
        AstNodeExpr* const posp = newRebasedIndexp(indexp, adtypep->lo());
        AstNodeExpr* const validp = newInArrayp(posp->cloneTreePure(false), adtypep);
        AstSel* const elemIndexp = new AstSel{fl, posp, 0, 32};
        elemIndexp->user1(true);
        nodep->bitp(elemIndexp);
        AstSFormatF* const selectp = editSMT(nodep, nodep->fromp(), nodep->bitp());
        VNRelinker handle;
        selectp->unlinkFrBack(&handle);
        const int width = adtypep->subDTypep()->width();
        AstCond* const condp
            = new AstCond{fl, validp, selectp,
                          getConstFormat(new AstConst{fl, AstConst::WidthedValue{}, width, 0})};
        condp->user1(true);
        handle.relink(condp);
        editSMT(condp, condp->condp(), condp->thenp(), condp->elsep());
    }
    void visit(AstArraySel* nodep) override {
        if (editFormat(nodep)) return;
        FileLine* const fl = nodep->fileline();
        // A two-state element at a constant index past the end reads zero (IEEE 1800-2023 7.4.6)
        const AstConst* const constp = VN_CAST(nodep->bitp(), Const);
        const AstBasicDType* const basicp = VN_CAST(nodep->dtypep()->skipRefp(), BasicDType);
        if (constp && basicp && !basicp->isFourstate()
            && constp->toUQuad() >= static_cast<uint64_t>(
                   VN_AS(nodep->fromp()->dtypep()->skipRefp(), UnpackArrayDType)
                       ->elementsConst())) {
            AstConst* const zerop = new AstConst{fl, AstConst::WidthedValue{}, nodep->width(), 0};
            nodep->replaceWith(zerop);
            VL_DO_DANGLING(pushDeletep(nodep), nodep);
            iterate(zerop);
            return;
        }
        VNRelinker handle;
        // Check if index actually references a rand variable (not just user1,
        // which can be over-marked in sum/with expansion contexts). A
        // std::randomize() with-clause argument carries no rand qualifier of
        // its own but is still part of the solve.
        bool indexIsRand = false;
        nodep->bitp()->foreach([&](const AstNodeVarRef* vrefp) {
            if (vrefp->varp()->rand().isRandomizable() || vrefp->varp()->isStdRandomizeArg()) {
                indexIsRand = true;
            }
        });
        if (m_nestedAccessp) {
            AstNodeExpr* const bitp = nodep->bitp()->cloneTreePure(false);
            AstNodeExpr* const bitFormatp
                = indexIsRand ? new AstSFormatF{bitp->fileline(), bitp->name(), false, nullptr}
                              : new AstSFormatF{bitp->fileline(), "%x", false, bitp};
            AstSFormatF* const herep
                = new AstSFormatF{nodep->fileline(), "%s.%s", false, bitFormatp};
            if (AstSel* const selp = VN_CAST(bitp, Sel)) {
                m_nestedAccessp->addVarNamePart(herep, selp->fromp()->name());
            } else {
                m_nestedAccessp->addVarNamePart(herep, bitp->name());
            }
            if (indexIsRand) {
                nodep->v3warn(E_UNSUPPORTED,
                              "Unsupported: Randomized index in complex expression");
                m_nestedAccessp->error();
                VL_DO_DANGLING(bitp->deleteTree(), bitp);
                return;
            }
        }
        if (indexIsRand && m_hardItem && !m_structSel && nodep->fromp()->user1()) {
            if (const AstUnpackArrayDType* const adtypep = rangeCheckedDTypep(nodep)) {
                if (AstNodeExpr* const indexp = indexAsWrittenp(nodep, adtypep->lo())) {
                    if (mayBeInvalid(indexp, adtypep)) {
                        selectInRange(nodep, indexp, adtypep);
                        return;
                    }
                }
            }
        }
        if (indexIsRand) {
            // Index depends on rand variable -- keep as SMT symbol.
            // Array index sort is 32-bit, so zero-extend narrower indices.
            AstNodeExpr* indexp = nodep->bitp()->unlinkFrBack(&handle);
            if (indexp->width() < 32) {
                AstExtend* const extendp = new AstExtend{fl, indexp, 32};
                extendp->user1(true);
                indexp = extendp;
            }
            handle.relink(indexp);
            AstSFormatF* const newp = editSMT(nodep, nodep->fromp(), indexp);
            renameArrayExpr(newp);
        } else {
            // Index is constant or non-rand -- format as hex literal.
            // Keep a pre-edit clone for the rand_mode hoist below.
            AstNodeExpr* const origp = nodep->cloneTree(false);
            AstNodeExpr* bitp = nodep->bitp()->unlinkFrBack(&handle);
            if (m_structSel) bitp = newStructIndexp(nodep, bitp);
            AstNodeExpr* const indexp = new AstSFormatF{fl, "#x%8x", false, bitp};
            handle.relink(indexp);
            AstSFormatF* const newp = editSMT(nodep, nodep->fromp(), indexp);
            renameArrayExpr(newp);
            if (!newp || !hoistRandModeOverSelectAndMember(newp, origp)) {
                VL_DO_DANGLING(origp->deleteTree(), origp);
            }
        }
    }
    // Whether the expression is an element of its class's instance rand_mode array or, when
    // allowed, of its static one, which are the only arrays a mode gate reads
    static bool isRandModeGate(const AstNodeExpr* exprp, bool allowStatic) {
        const AstDynArraySel* const atp = VN_CAST(exprp, DynArraySel);
        if (!atp) return false;
        const AstVar* varp = nullptr;
        if (const AstVarRef* const refp = VN_CAST(atp->fromp(), VarRef)) {
            varp = refp->varp();
        } else if (const AstMemberRef* const memberRefp = VN_CAST(atp->fromp(), MemberRef)) {
            varp = memberRefp->varp();
        }
        if (!varp) return false;
        const AstClass* const classp = VN_AS(varp->user2p(), Class);
        return classp->user2p() == varp || allowStatic;
    }
    // Whether a frozen static element can be read as its value without exposing another bug:
    // fixed arrays at known indices, in range in struct arrays, not under a solved select
    bool isStaticFrozenReadable(const AstNodeExpr* origp) const {
        if (m_inRandSel || !origp->dtypep()->skipRefp()->isIntegralOrPacked()) return false;
        const AstNodeExpr* exprp = origp;
        bool inStruct = false;
        while (true) {
            if (const AstStructSel* const memberp = VN_CAST(exprp, StructSel)) {
                inStruct = true;
                exprp = memberp->fromp();
                continue;
            }
            const AstArraySel* const selp = VN_CAST(exprp, ArraySel);
            if (!selp) break;
            const AstUnpackArrayDType* const adtypep
                = VN_AS(selp->fromp()->dtypep()->skipRefp(), UnpackArrayDType);
            const AstConst* const constp = VN_CAST(selp->bitp(), Const);
            if (!constp || constp->num().isAnyXZ()
                || (inStruct
                    && constp->toUQuad() >= static_cast<uint64_t>(adtypep->elementsConst()))) {
                return false;
            }
            exprp = selp->fromp();
        }
        const AstNodeVarRef* const refp = VN_CAST(exprp, NodeVarRef);
        // A static named like a rand variable of another class shares its solver variable
        if (exprp == origp || !refp || m_modeVars.isSharedRandName(refp->varp()->name())) {
            return false;
        }
        // Designs where the solve this read makes possible would show another bug
        return !m_modeVars.argListCalls() && !(m_inSoft && m_modeVars.disableSofts())
               && !m_modeVars.objectModeCalls();
    }
    // Lift a rand_mode Cond above the (select ...) chain of a frozen array element.
    bool hoistRandModeOverSelectAndMember(AstSFormatF* newp, AstNodeExpr* origp) {
        if (m_deferRandModeHoist) return false;
        // Only for selects yielding a non-array element (full chains)
        if (VN_IS(origp->dtypep()->skipRefp(), UnpackArrayDType)) return false;
        // Walk nested "(select %s %s)" frames down to a mode-gating AstCond
        std::vector<AstSFormatF*> frames;
        AstCond* modeCondp = nullptr;
        const bool staticGate = isStaticFrozenReadable(origp);
        for (AstSFormatF* curp = newp;
             curp
             && (curp->name() == "(select %s %s)" || curp->name() == "%s.%s"
                 || curp->name().rfind("%s.", 0) == 0);) {
            AstNodeExpr* const firstp = curp->exprsp();
            frames.push_back(curp);
            if (AstCond* const condp = VN_CAST(firstp, Cond)) {
                if (isRandModeGate(condp->condp(), staticGate)) modeCondp = condp;
                break;
            }
            curp = VN_CAST(firstp, SFormatF);
        }
        if (!modeCondp) return false;
        FileLine* const fl = newp->fileline();
        AstNodeExpr* const modep = modeCondp->condp()->unlinkFrBack();
        AstNodeExpr* activep = modeCondp->thenp()->unlinkFrBack();
        // Rebuild the select chain text around the SMT name, innermost first
        for (auto it = frames.rbegin(); it != frames.rend(); ++it) {
            AstNodeExpr* const remainingArgsp = VN_CAST((*it)->exprsp()->nextp(), NodeExpr);
            if (remainingArgsp) { remainingArgsp->unlinkFrBackWithNext(); }
            activep = new AstSFormatF{fl, (*it)->name(), false,
                                      AstNode::addNext(activep, remainingArgsp)};
        }
        AstCond* const hoistp = new AstCond{fl, modep, activep, getConstFormat(origp)};
        hoistp->user1(true);  // Mark as formatted
        newp->replaceWith(hoistp);
        VL_DO_DANGLING(pushDeletep(newp), newp);
        return true;
    }
    void visit(AstMemberRef* nodep) override {
        // Check if rootVar is globalConstrained
        if (nodep->varp()->rand().isRandomizable() && nodep->fromp()) {
            FileLine* const fl = nodep->fileline();
            if (m_nestedAccessp) {
                AstSFormatF* const formatp = new AstSFormatF{fl, nodep->name(), false, nullptr};
                m_nestedAccessp->addVarNamePart(new AstSFormatF{fl, "%s.%s", false, formatp},
                                                nodep->name());
            }
            AstNode* rootNodep = nodep->fromp();
            while (const AstMemberRef* const memberRefp = VN_CAST(rootNodep, MemberRef)) {
                rootNodep = memberRefp->fromp();
            }

            AstNodeSel* arraySelp = VN_CAST(rootNodep, ArraySel);
            if (!arraySelp) arraySelp = VN_CAST(rootNodep, AssocSel);

            if (arraySelp) {
                AstNodeDType* const arrayDtp = arraySelp->fromp()->dtypep()->skipRefp();
                AstNodeDType* const elemDtp
                    = arrayDtp->subDTypep() ? arrayDtp->subDTypep()->skipRefp() : nullptr;
                if (const AstClassRefDType* const elemRefDtp = VN_CAST(elemDtp, ClassRefDType)) {
                    const AstVarRef* const arrayRefp = VN_CAST(arraySelp->fromp(), VarRef);
                    const bool isSimple = nodep->fromp() == rootNodep && arrayRefp;
                    AstArraySel* const fixedSelp = VN_CAST(arraySelp, ArraySel);
                    const AstUnpackArrayDType* const choiceDtp
                        = isSimple && fixedSelp
                              ? elementChoiceDTypep(nodep, fixedSelp, arrayRefp->varp(),
                                                    elemRefDtp->classp())
                              : nullptr;
                    if (choiceDtp) {
                        AstNodeExpr* const choicep
                            = newElementChoicep(nodep, fixedSelp, choiceDtp);
                        nodep->replaceWith(choicep);
                        VL_DO_DANGLING(pushDeletep(nodep), nodep);
                        iterateAndNextNull(choicep);
                        return;
                    }
                    if (!isSimple && !m_nestedAccessp) {
                        m_nestedAccessp = new NestedAccessPath(nodep->cloneTree(false),
                                                               &m_firstExpressionInsideIndexp);
                        AstSFormatF* const formatp
                            = new AstSFormatF{fl, nodep->name(), false, nullptr};
                        m_nestedAccessp->addVarNamePart(
                            new AstSFormatF{fl, "%s.%s", false, formatp}, nodep->name());
                    }
                    VL_RESTORER(m_structSel);
                    m_structSel = true;
                    nodep->user1(true);
                    arraySelp->user1(true);
                    AstNodeExpr* const origp = nodep->cloneTree(false);
                    iterateChildren(nodep);
                    AstSFormatF* const newp = new AstSFormatF{fl, "%s." + nodep->name(), false,
                                                              nodep->fromp()->unlinkFrBack()};
                    nodep->replaceWith(newp);
                    if (!hoistRandModeOverSelectAndMember(newp, origp))
                        VL_DO_DANGLING(origp->deleteTree(), origp);
                    VL_DO_DANGLING(pushDeletep(nodep), nodep);
                    VL_DO_DANGLING(delete m_nestedAccessp, m_nestedAccessp);
                    return;
                }
            }
            // Check if the root variable participates in global constraints
            if (const AstVarRef* const varRefp = VN_CAST(rootNodep, VarRef)) {
                AstVar* const constrainedVarp = varRefp->varp();
                if (constrainedVarp->globalConstrained()) {
                    bool const beforeIterate = m_nestedAccessp;
                    // Global constraint - unwrap the MemberRef
                    iterateChildren(nodep);
                    if (beforeIterate) {
                        nodep->replaceWith(new AstSFormatF{fl, "%s." + nodep->name(), false,
                                                           nodep->fromp()->unlinkFrBack()});
                    } else {
                        nodep->replaceWith(nodep->fromp()->unlinkFrBack());
                    }
                    VL_DO_DANGLING(nodep->deleteTree(), nodep);
                    return;
                }
            }
        }
        // Handle MemberRef references created by captureRefByThis()
        if (VN_IS(nodep->fromp(), VarRef)
            && nodep->fromp()->user1()  // Depending on a randomized variable
            && nodep->user2p()  // Pointer to containing module
            && VN_AS(nodep->user2p(), NodeModule) == nodep->varp()->user2p()) {
            // Convert to VarRef
            AstVarRef* const varRefp
                = new AstVarRef{nodep->fileline(), nodep->varp(), VAccess::READ};
            varRefp->user1(nodep->varp()->rand().isRandomizable());
            varRefp->classOrPackagep(VN_AS(nodep->user2p(), NodeModule));
            nodep->replaceWith(varRefp);
            VL_DO_DANGLING(pushDeletep(nodep), nodep);
            visit(varRefp);
        } else if (nodep->user1() && isFrontElementSel(nodep->fromp())) {
            // Class ref array element member access (e.g., items[i].val)
            const AstNodeSel* const selp = VN_AS(nodep->fromp(), NodeSel);
            AstNodeDType* const arrayDtp = selp->fromp()->dtypep()->skipRefp();
            AstNodeDType* const elemDtp = arrayDtp->subDTypep()->skipRefp();
            if (VN_IS(elemDtp, ClassRefDType)) {
                AstNodeExpr* const origp = nodep->cloneTree(false);
                VL_RESTORER(m_structSel);
                m_structSel = true;
                {
                    VL_RESTORER(m_deferRandModeHoist);
                    m_deferRandModeHoist = true;
                    iterateChildren(nodep);
                }
                FileLine* const fl = nodep->fileline();
                AstSFormatF* newp = nullptr;
                if (AstSFormatF* const fromp = VN_CAST(nodep->fromp(), SFormatF)) {
                    if (fromp->name() == "%s.%s") {
                        newp = new AstSFormatF{fl, "%s.%s." + nodep->name(), false,
                                               fromp->exprsp()->cloneTreePure(true)};
                    } else {
                        newp = new AstSFormatF{fl, fromp->name() + "." + nodep->name(), false,
                                               nullptr};
                    }
                } else {
                    newp = new AstSFormatF{fl, nodep->name(), false, nullptr};
                }
                nodep->replaceWith(newp);
                VL_DO_DANGLING(pushDeletep(nodep), nodep);
                if (!hoistRandModeOverSelectAndMember(newp, origp)) {
                    VL_DO_DANGLING(pushDeletep(origp), origp);
                }
                return;
            }
            // Not a class ref element, fall through to normal handling
            iterateChildren(nodep);
            nodep->replaceWith(nodep->fromp()->unlinkFrBack());
            VL_DO_DANGLING(nodep->deleteTree(), nodep);
            return;
        } else if (nodep->user1()) {
            iterateChildren(nodep);
            nodep->replaceWith(nodep->fromp()->unlinkFrBack());
            VL_DO_DANGLING(nodep->deleteTree(), nodep);
            return;
        } else {
            editFormat(nodep);
        }
    }
    void visit(AstSFormatF* nodep) override {}
    void visit(AstConstraintIf* nodep) override {
        // Outside a fold, this if's branches are folded here and m_constraintVars collects
        // their names for the constraint replacing it; a nested if adds to its parent's fold
        const bool foldOwner = !m_wantSingle;
        UASSERT_OBJ(!foldOwner || m_constraintVars.empty(), nodep,
                    "Constraint names of an earlier fold were not taken over");
        UASSERT_OBJ(!foldOwner || m_foldNullCheckFromps.empty(), nodep,
                    "Null checks of an earlier fold were not taken over");
        AstNodeExpr* newp = nullptr;
        FileLine* const fl = nodep->fileline();
        VL_RESTORER(m_nullCheckFrompsp);
        if (foldOwner && !m_inlineInitBlockp) m_nullCheckFrompsp = &m_foldNullCheckFromps;
        AstNodeExpr* const thenp = editSingle(fl, nodep->thensp());
        AstNodeExpr* const elsep = editSingle(fl, nodep->elsesp());
        if (thenp && elsep) {
            newp = new AstCond{fl, nodep->condp()->unlinkFrBack(), thenp, elsep};
        } else if (thenp) {
            newp = new AstLogIf{fl, nodep->condp()->unlinkFrBack(), thenp};
        } else if (elsep) {
            AstNodeExpr* const condp = nodep->condp()->unlinkFrBack();
            AstNodeExpr* const notp = new AstLogNot{fl, condp};
            notp->user1(condp->user1());  // Solver-dependent exactly when the condition is.
            newp = new AstLogIf{fl, notp, elsep};
        }
        if (newp) {
            newp->dtypeSetBit();  // Result is boolean (prevents bare-var != 0 wrapping)
            newp->user1(true);  // Assume result-dependent
            AstConstraintExpr* const exprp = new AstConstraintExpr{fl, newp};
            nodep->replaceWith(exprp);
            // Iterated next (AstNode::iterateAndNext), and takes over the folded names
            if (foldOwner) m_foldTakerp = exprp;
        } else {
            nodep->unlinkFrBack();
        }
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
    }
    void visit(AstGenBlock* nodep) override {
        // Dubious but this is what we used to do. Does that mean no randomzie
        // methods work under a generage block?
    }
    void visit(AstConstraintForeach* nodep) override {
        // Convert to plain foreach
        FileLine* const fl = nodep->fileline();
        VL_RESTORER_COPY(m_foreachArrays);
        markIterated(nodep->headerp()->fromp());
        if (!nodep->bodyp()) {
            nodep->unlinkFrBack();
        } else if (m_wantSingle) {
            if (AstNodeExpr* const itemp = editSingle(fl, nodep->bodyp())) {
                AstVar* const textVarp = newTextVarp(nodep);
                AstNodeStmt* const bodyp
                    = prependDistPreamble(nodep, newTermAppendp(fl, textVarp, itemp));
                nodep->replaceWith(newTextBuildp(
                    fl, textVarp, "", new AstForeach{fl, nodep->headerp()->unlinkFrBack(), bodyp},
                    newTextApplyp(fl, textVarp, "bvand", "#b1")));
            } else {
                nodep->unlinkFrBack();  // The body folded to nothing, e.g. only empty sets.
            }
        } else {
            VL_RESTORER(m_foreachBodyp);
            VL_RESTORER_COPY(m_foreachIdxVars);
            VL_RESTORER_COPY(m_foreachDims);
            const AstNodeVarRef* const arrayRefp = VN_CAST(nodep->headerp()->fromp(), NodeVarRef);
            int dim = 0;
            for (AstNode* const elemp : nodep->headerp()->elementspList()) {
                if (const AstVar* const varp = VN_CAST(elemp, Var)) {
                    m_foreachIdxVars.insert(varp);
                    if (arrayRefp) m_foreachDims[varp] = {arrayRefp->varp(), dim};
                }
                ++dim;
            }
            AstBegin* const holderp
                = SmtUtil::newItemsHolderp(fl, nodep->bodyp()->unlinkFrBackWithNext());
            m_foreachBodyp = holderp;
            AstNodeStmt* const bodyp = prependDistPreamble(nodep, holderp);
            nodep->replaceWith(
                new AstBegin{fl, m_uniqueNames.get("__VrandBlock"),
                             new AstForeach{fl, nodep->headerp()->unlinkFrBack(), bodyp}, true});
            iterateAndNextNull(holderp->declsp());
            SmtUtil::replaceWithLowered(holderp);
        }
        UASSERT_OBJ(!nodep->user3p(), nodep, "Dist bucket preamble not injected into foreach");
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
    }
    void visit(AstConstraintBefore* nodep) override {
        // Generate solveBefore() calls for each (lhs, rhs) variable pair.
        // Do NOT iterate children -- these are variable references, not constraint expressions.
        FileLine* const fl = nodep->fileline();
        AstNodeModule* const genModp = VN_AS(m_genp->user2p(), NodeModule);

        for (AstNodeExpr* const lhsp : nodep->lhsspList()) {
            if (const AstCMethodHard* const methodp = VN_CAST(lhsp, CMethodHard)) {
                if (methodp->method() == VCMethod::ASSOC_SIZE) continue;
            }
            AstNodeExpr* const lhsTestp = buildSolveBeforeNameExpr(fl, lhsp);
            if (!lhsTestp) {
                lhsp->v3fatalSrc("Unexpected expression type in solve...before lhs");
                continue;
            }
            VL_DO_DANGLING(lhsTestp->deleteTree(), lhsTestp);
            for (AstNodeExpr* const rhsp : nodep->rhsspList()) {
                if (const AstCMethodHard* const methodp = VN_CAST(rhsp, CMethodHard)) {
                    if (methodp->method() == VCMethod::ASSOC_SIZE) continue;
                }
                AstNodeExpr* const rhsNamep = buildSolveBeforeNameExpr(fl, rhsp);
                if (!rhsNamep) {
                    rhsp->v3fatalSrc("Unexpected expression type in solve...before rhs");
                    continue;
                }
                AstCMethodHard* const callp = new AstCMethodHard{
                    fl, new AstVarRef{fl, genModp, m_genp, VAccess::READWRITE},
                    VCMethod::RANDOMIZER_SOLVE_BEFORE};
                callp->dtypeSetVoid();
                callp->addPinsp(buildSolveBeforeNameExpr(fl, lhsp));
                callp->addPinsp(rhsNamep);
                nodep->addHereThisAsNext(callp->makeStmt());
            }
        }
        VL_DO_DANGLING(nodep->unlinkFrBack()->deleteTree(), nodep);
    }
    // Whether the elements of a fixed-size array can be constrained distinct, warning if not
    static bool isUniqueSizeSupported(AstConstraintUnique* nodep, uint32_t elements) {
        if (elements <= v3Global.opt.constraintUniqueLimit()) return true;
        nodep->v3warn(CONSTRAINTIGN, "Unsupported: Unique constraint on static arrays of size > "
                                         << v3Global.opt.constraintUniqueLimit());
        return false;
    }
    // Constrain the elements of an array row to be distinct
    void lowerUniqueRow(AstConstraintUnique* nodep, AstNodeExpr* rowp) {
        FileLine* const fl = nodep->fileline();
        const int elements = VN_AS(rowp->dtypep()->skipRefp(), UnpackArrayDType)->elementsConst();
        if (!isUniqueSizeSupported(nodep, elements)) {
            nodep->unlinkFrBack();
            VL_DO_DANGLING(pushDeletep(nodep), nodep);
            return;
        }
        // Element names go to the replacing constraint or the enclosing fold
        VL_RESTORER(m_constraintVarsp);
        m_constraintVarsp = &m_constraintVars;
        std::string format = "(__Vbv (distinct";
        AstNodeExpr* elemsp = nullptr;
        // Distinctness ignores element order, so a slice is lowered as its ascending range
        const AstSliceSel* const slicep = VN_CAST(rowp, SliceSel);
        AstNodeExpr* const fromp = slicep ? slicep->fromp() : rowp;
        const int lo = slicep ? slicep->declRange().lo() : 0;
        for (int i = 0; i < elements; ++i) {
            AstArraySel* const elemp = new AstArraySel{fl, fromp->cloneTree(false), lo + i};
            elemp->user1(rowp->user1());
            elemsp = AstNode::addNext(elemsp, VN_AS(iterateSubtreeReturnEdits(elemp), NodeExpr));
            format += " %s";
        }
        AstSFormatF* const distinctp = new AstSFormatF{fl, format + "))", false, elemsp};
        if (m_wantSingle) {
            nodep->replaceWith(distinctp);
        } else {
            AstConstraintExpr* const exprp = new AstConstraintExpr{fl, distinctp};
            nodep->replaceWith(exprp);
            // Visited next, and takes over the names
            m_foldTakerp = exprp;
        }
        VL_DO_DANGLING(pushDeletep(nodep), nodep);
    }
    void visit(AstConstraintUnique* nodep) override {
        // A sole member that is not a variable is an array row
        if (!nodep->rangesp()->nextp() && !VN_IS(nodep->rangesp(), VarRef)) {
            lowerUniqueRow(nodep, nodep->rangesp());
            return;
        }
        FileLine* const fl = nodep->fileline();

        AstBegin* initp;
        AstVar* genVarp;
        AstNodeModule* genModp = nullptr;
        if (m_inlineInitBlockp) {
            // A randomize() with {} inline block's own per-invocation
            // function/generator, as every other write_var call site in this
            // visitor already uses. Registering there instead of unconditionally
            // into the class's constructor/persistent generator lets the
            // registration re-run on every call, seeing the array's current
            // (possibly just-resolved-this-call) size, rather than freezing it at
            // construction time. Its generator is a function-local var referenced
            // directly, with no module qualifier (genModp stays null).
            initp = m_inlineInitBlockp;
            genVarp = m_genp;
        } else {
            initp = newInitBlockp(VN_AS(m_memberMap.findMember(m_classp, "new"), NodeFTask));
            genVarp = SmtUtil::getRandomGenerator(m_classp);
            UASSERT_OBJ(genVarp, nodep, "No generator variable");
            genModp = VN_AS(genVarp->user2p(), NodeModule);
            UASSERT_OBJ(genModp, nodep, "genVarp has no NodeModule set");
        }
        // Every remaining ConstraintExprVisitor construction site passes a non-null
        // genp whenever m_classp is set (class-level: only reached inside
        // `if (genp) {...}` in visit(AstClass*); with{}-block: always a freshly
        // created local generator var), so genVarp can no longer be null here.
        UASSERT_OBJ(genVarp, nodep, "No generator variable");
        const auto genVarRefp = [&](VAccess access) -> AstVarRef* {
            return genModp ? new AstVarRef{fl, genModp, genVarp, access}
                           : new AstVarRef{fl, genVarp, access};
        };

        // Registration calls emitted where the unique statement stood, so they end up
        // in the constraint setup task and re-run on every randomize()
        AstNode* setupStmtsp = nullptr;
        // Under a condition the distinctness must instead become part of the guarded
        // constraint expression, which needs an element count known at verilation time
        std::vector<std::string> smtExprs;
        AstNodeExpr* smtArgsp = nullptr;  // Values of state arrays, in text order
        const auto addUniqueCall = [&](const AstVar* const varp) {
            AstCMethodHard* const randUniqueCallp = new AstCMethodHard{
                fl, genVarRefp(VAccess::READ), VCMethod::RANDOMIZER_UNIQUE,
                new AstConst{fl, AstConst::String{}, SmtUtil::varName(varp->name())}};
            randUniqueCallp->dtypep(nodep->findVoidDType());
            randUniqueCallp->addPinsp(new AstConst{fl, *m_uniqueConstraintIdp});
            setupStmtsp = AstNode::addNext(setupStmtsp, new AstStmtExpr{fl, randUniqueCallp});
        };
        // Scalars join only members of equivalent types (IEEE 1800-2023 18.5.4) that are all
        // random variables, as the solver holds no other member
        const AstNodeDType* leafDtp = nullptr;
        bool scalarsJoin = true;
        for (const AstNodeExpr* const itemp : nodep->rangespList()) {
            const AstVarRef* const varRefp = VN_CAST(itemp, VarRef);
            if (!varRefp || !varRefp->user1()) {
                scalarsJoin = false;
                continue;
            }
            const AstNodeDType* dtp = varRefp->varp()->dtypep()->skipRefToEnump();
            if (dtp->isNonPackedArray()) dtp = dtp->subDTypep();
            if (!leafDtp) leafDtp = dtp;
            scalarsJoin &= AstNode::computeCastable(leafDtp, dtp, nullptr).isSameish();
        }
        for (AstNodeExpr* const itemp : nodep->rangespList()) {
            if (AstVarRef* const varRefp = VN_CAST(itemp, VarRef)) {
                AstVar* const varp = varRefp->varp();
                AstNodeModule* const varModp = VN_AS(varp->user2p(), NodeModule);
                UASSERT_OBJ(varModp, nodep, "varp has no NodeModule set");
                AstNodeDType* const dtypep = varp->dtypep()->skipRefp();

                const static auto dynDTypeSupported
                    = [](const AstNodeDType* const dtypep) -> bool {
                    return VN_IS(dtypep, DynArrayDType) || VN_IS(dtypep, QueueDType)
                           || VN_IS(dtypep, AssocArrayDType);
                };

                // Establish it is an array before asking for its element type
                uint64_t elemWidth;
                uint32_t staticSize = 0;  // Element count, zero when only known at run time
                if (const AstUnpackArrayDType* const up = VN_CAST(dtypep, UnpackArrayDType)) {
                    const AstRange* const rangep = up->rangep();
                    UASSERT_OBJ(rangep && VN_IS(rangep->leftp(), Const)
                                    && VN_IS(rangep->rightp(), Const),
                                nodep, "Unpack array does not have a constant range");
                    staticSize = up->elementsConst();
                    if (!isUniqueSizeSupported(nodep, staticSize)) continue;
                    elemWidth = static_cast<uint64_t>(varp->dtypep()->width());
                } else if (dynDTypeSupported(dtypep)) {
                    elemWidth = static_cast<uint64_t>(dtypep->subDTypep()->width());
                } else if (scalarsJoin && dtypep->isIntegralOrPacked() && !varp->isRandC()) {
                    if (m_wantSingle) {
                        nodep->v3warn(CONSTRAINTIGN,
                                      "Unsupported: Unique constraint on scalar and array "
                                      "members inside conditional constraint");
                        continue;
                    }
                    // Registered as a solver variable whose name joins no constraint's list
                    AstNot* const holderp = new AstNot{fl, varRefp->cloneTree(false)};
                    std::set<std::string> names;
                    VL_RESTORER(m_constraintVarsp);
                    // cppcheck-suppress danglingLifetime
                    m_constraintVarsp = &names;
                    iterate(holderp->lhsp());
                    VL_DO_DANGLING(pushDeletep(holderp), holderp);
                    addUniqueCall(varp);
                    continue;
                } else {
                    nodep->v3warn(CONSTRAINTIGN, "Unsupported: Unique constraint on "
                                                     << dtypep->prettyDTypeName(false));
                    continue;
                }

                // Ensure it is ONLY 1-D by checking that the element type is not an array/queue
                const AstNodeDType* const subp = dtypep->subDTypep()->skipRefp();
                if (VN_IS(subp, NodeArrayDType) || VN_IS(subp, QueueDType)
                    || VN_IS(subp, DynArrayDType) || VN_IS(subp, AssocArrayDType)
                    || VN_IS(subp, WildcardArrayDType)) {
                    nodep->v3warn(CONSTRAINTIGN,
                                  "Unsupported: Unique constraint on multidimensional arrays");
                    continue;
                }

                if (m_wantSingle && !staticSize) {
                    nodep->v3warn(CONSTRAINTIGN,
                                  "Unsupported: Unique constraint on dynamically sized array "
                                  "inside conditional constraint");
                    continue;
                }

                // A fixed size state array keeps its values, as with rand_mode(0). Its solver
                // name is its own only in a class without base or derived classes
                const bool keepValues = !varRefp->user1() && staticSize && varModp == m_classp
                                        && !m_classp->isExtended();

                // A with{}-block's own registration must use the per-instance
                // m_inlineWrittenVars (fresh for each ConstraintExprVisitor pass), not
                // the permanent, compile-time-once AstVar::user3() -- otherwise a
                // unique{} target that isn't itself size-constrained (so the two-phase
                // solve's manual refresh loop doesn't cover it) never gets write_var'd
                // again on the second pass, once the class generator copy in between
                // has dropped its first-pass registration. This mirrors the general
                // (non-unique) write_var dedup a few hundred lines up, which already
                // makes exactly this distinction.
                const std::string smtName = SmtUtil::varName(varp->name());
                const bool alreadyWritten
                    = m_inlineInitBlockp ? m_inlineWrittenVars.count(smtName) > 0 : varp->user3();
                if (!alreadyWritten) {
                    varp->user3(true);  // Solver owns it; __VBasicRand must not overwrite
                    if (m_inlineInitBlockp) m_inlineWrittenVars.insert(smtName);
                    // Convert to C string
                    AstNodeExpr* const varnamep
                        = new AstCExpr{fl, AstCExpr::Pure{}, "\"" + smtName + "\"", varp->width()};

                    AstCMethodHard* const writeVarCallp = new AstCMethodHard{
                        fl, genVarRefp(VAccess::READ), VCMethod::RANDOMIZER_WRITE_VAR};
                    AstVarRef* const argVarRefp = new AstVarRef{fl, varp, VAccess::READ};
                    if (m_classp) argVarRefp->classOrPackagep(varModp);
                    writeVarCallp->addPinsp(argVarRefp);
                    writeVarCallp->addPinsp(new AstConst{fl, AstConst::Unsized64{}, elemWidth});
                    writeVarCallp->addPinsp(varnamep);
                    writeVarCallp->addPinsp(new AstConst{fl, 1});  // Dimension
                    const RandomizeMode randMode = {.asUQuad = varp->user1()};
                    if (randMode.usesMode) {
                        writeVarCallp->addPinsp(
                            new AstConst{fl, AstConst::Unsized64{}, randMode.index});
                    }
                    writeVarCallp->dtypeSetVoid();
                    initp->addStmtsp(new AstStmtExpr{fl, writeVarCallp});
                    if (keepValues) {
                        AstCMethodHard* const disablep = new AstCMethodHard{
                            fl, genVarRefp(VAccess::READ), VCMethod::RANDOMIZER_SET_VAR_DISABLED,
                            varnamep->cloneTree(false)};
                        disablep->dtypeSetVoid();
                        initp->addStmtsp(new AstStmtExpr{fl, disablep});
                    }
                }

                // A solver-sized container is resized between solve passes; joining the
                // size-constrained set gets its element table refreshed in between
                if (varp->user4p() && m_sizeConstrainedArraysp) {
                    m_sizeConstrainedArraysp->insert(varp);
                }

                if (m_wantSingle) {
                    // Fewer than two elements are trivially distinct
                    if (staticSize < 2) continue;
                    // Named in the text below, so the folded constraint must record it too.
                    // Visited from the if's fold, outside any constraint expression, so
                    // m_constraintVarsp is not set: add to the fold's names directly
                    if (!keepValues) m_constraintVars.insert(smtName);
                    std::string exprStr = "(__Vbv (distinct";
                    for (uint32_t i = 0; i < staticSize; ++i) {
                        if (keepValues) {
                            AstNodeExpr* const elemp = new AstArraySel{
                                fl, varRefp->cloneTree(false), static_cast<int>(i)};
                            exprStr += (elemp->width() & 3) ? " #b%b" : " #x%x";
                            smtArgsp = AstNode::addNext(smtArgsp, elemp);
                        } else {
                            exprStr += " (select " + smtName + " #x";
                            for (int shift = 28; shift >= 0; shift -= 4) {
                                exprStr += "0123456789abcdef"[(i >> shift) & 0xf];
                            }
                            exprStr += ')';
                        }
                    }
                    smtExprs.emplace_back(exprStr + "))");
                    continue;
                }

                addUniqueCall(varp);
            }
        }
        ++(*m_uniqueConstraintIdp);
        if (m_wantSingle && !smtExprs.empty()) {
            std::string exprStr = smtExprs.front();
            if (smtExprs.size() > 1) {
                exprStr = "(bvand";
                for (const std::string& oneExprp : smtExprs) exprStr += " " + oneExprp;
                exprStr += ')';
            }
            AstSFormatF* const newp = new AstSFormatF{fl, exprStr, false, smtArgsp};
            nodep->replaceWith(newp);
            VL_DO_DANGLING(pushDeletep(nodep), nodep);
            return;
        }
        if (setupStmtsp) nodep->addHereThisAsNext(setupStmtsp);
        nodep->unlinkFrBack();
        VL_DO_DANGLING(pushDeletep(nodep), nodep);
    }

    void visit(AstConstraintExpr* nodep) override {
        // IEEE 1800-2023 18.5.13: 'disable soft' is a meta-level directive on
        // the constraint graph, lowered to a void RANDOMIZER_DISABLE_SOFT
        // call.  Conditional occurrences (if / foreach / implication body)
        // are rewritten by extractConditionalDisableSofts() before this
        // visitor runs, so anything we see here is unconditional.
        VL_RESTORER(m_firstExpressionInsideIndexp);
        // Outside a fold this constraint is emitted here with only its own names: those it
        // records, plus the folded names when it replaces an if (see visit(AstConstraintIf*))
        std::set<std::string> vars;
        std::vector<AstNodeExpr*> nullCheckFromps;
        if (!m_wantSingle) {
            if (nodep == m_foldTakerp) {
                vars.swap(m_constraintVars);
                nullCheckFromps.swap(m_foldNullCheckFromps);
                m_foldTakerp = nullptr;
            } else {
                m_elemArrays.clear();
                m_sizeArrays.clear();
                m_iterates = false;
                m_plainSelect = false;
            }
            UASSERT_OBJ(m_constraintVars.empty(), nodep,
                        "Constraint names carried over from another constraint");
        }
        VL_RESTORER(m_constraintVarsp);
        m_constraintVarsp = m_wantSingle ? &m_constraintVars : &vars;
        std::set<uint32_t> softIds;
        VL_RESTORER(m_softIdsp);
        m_softIdsp = nodep->isSoft() && !m_wantSingle ? &softIds : nullptr;
        VL_RESTORER(m_constraintMatchByText);
        m_constraintMatchByText = false;
        VL_RESTORER(m_hardItem);
        m_hardItem
            = !nodep->isSoft() && !nodep->user4()
              && !nodep->exprp()->exists([](const AstSel* selp) { return selp->lsbp()->user1(); });
        std::vector<std::pair<AstSFormatF*, AstNodeBiop*>> softWholes;
        VL_RESTORER(m_softWholesp);
        m_softWholesp = nodep->isSoft() && !m_wantSingle ? &softWholes : nullptr;
        VL_RESTORER(m_nullCheckFrompsp);
        if (!m_wantSingle && !m_inlineInitBlockp) m_nullCheckFrompsp = &nullCheckFromps;
        if (nodep->isDisableSoft()) {
            nodep->replaceWith(buildDisableSoftCallStmt(nodep));
            VL_DO_DANGLING(nodep->deleteTree(), nodep);
            return;
        }
        VL_RESTORER(m_withMarksAll);
        // A 'disable soft' matches soft constraints by their solver text, which value reads change
        m_withMarksAll = nodep->isSoft();
        // IEEE 1800-2023 18.5.1: A bare expression used as a constraint is
        // implicitly treated as "expr != 0" when wider than 1 bit.
        // Must wrap before iterateChildren, which converts to SMT format.
        // An already lowered term is boolean.
        {
            AstNodeExpr* const exprp = nodep->exprp();
            if (exprp->width() > 1 && !VN_IS(exprp, SFormatF)) {
                FileLine* const fl = exprp->fileline();
                const V3Number numZero{fl, exprp->width(), 0};
                AstNodeExpr* const neqp
                    = new AstNeq{fl, exprp->unlinkFrBack(), new AstConst{fl, numZero}};
                neqp->user1(true);  // Mark as rand-dependent for SMT path
                nodep->exprp(neqp);
            }
        }
        VL_RESTORER_CLEAR(m_positives);
        markPositive(nodep->exprp());
        if (nodep->isSoft() && !m_wantSingle) SoftOperandVisitor{*this, nodep->exprp()};
        VL_RESTORER(m_elementsExistp);
        VL_RESTORER_CLEAR(m_pathGuards);
        m_elementsExistp = nullptr;
        {
            VL_RESTORER(m_inSoft);
            m_inSoft = nodep->isSoft();
            iterateChildren(nodep);
        }
        // Matched by text, a soft constraint keeps the whole compares 'disable soft' searches
        for (const auto& wholeCopy : softWholes) {
            if (!m_constraintMatchByText) unrollCompare(wholeCopy.first, wholeCopy.second);
            wholeCopy.second->deleteTree();
        }
        if (m_elementsExistp) {
            nodep->exprp(newExistsAndp(m_elementsExistp, nodep->exprp()->unlinkFrBack()));
        }
        if (m_wantSingle) {
            nodep->replaceWith(nodep->exprp()->unlinkFrBack());
            VL_DO_DANGLING(nodep->deleteTree(), nodep);
            return;
        }
        // Emit as soft or hard constraint per IEEE 1800-2023 18.5.13
        const VCMethod method
            = nodep->isSoft() ? VCMethod::RANDOMIZER_SOFT : VCMethod::RANDOMIZER_HARD;
        AstCMethodHard* const callp = new AstCMethodHard{
            nodep->fileline(),
            new AstVarRef{nodep->fileline(), VN_AS(m_genp->user2p(), NodeModule), m_genp,
                          VAccess::READWRITE},
            method, nodep->exprp()->unlinkFrBack()};
        callp->dtypeSetVoid();
        if (m_constraintMatchByText) softIds.clear();
        std::string ids;
        for (const uint32_t id : softIds) ids += (ids.empty() ? "" : ", ") + std::to_string(id);
        // hard() pin layout is asserted in EmitCFunc: the variable list is always pin 2
        callp->addPinsp(
            new AstCExpr{nodep->fileline(), AstCExpr::Pure{},
                         nodep->isSoft() ? "{" + ids + "}" : constraintVarsList(vars)});
        // Pass filename, lineno, and source as separate arguments
        // This allows EmitC to call protect() on filename, similar to VL_STOP
        // Add filename parameter
        if (method == VCMethod::RANDOMIZER_HARD) {
            callp->addPinsp(new AstCExpr{nodep->fileline(), AstCExpr::Pure{},
                                         "\"" + nodep->fileline()->filename() + "\""});
        }
        // Add line number parameter
        const uint32_t lineno = static_cast<uint32_t>(nodep->fileline()->lineno());
        callp->addPinsp(new AstConst{nodep->fileline(), lineno});
        // Add source text parameter (empty if --protect-ids to avoid source leakage)
        std::string prettyText;
        if (!v3Global.opt.protectIds()) {
            prettyText = V3OutFormatter::quoteNameControls(nodep->fileline()->prettySource());
        }
        callp->addPinsp(
            new AstCExpr{nodep->fileline(), AstCExpr::Pure{}, "\"" + prettyText + "\""});
        AstNodeStmt* const stmtp = callp->makeStmt();
        const bool sizeDomain = m_sizeSolvep && m_sizeSolvep->sizeDomainps.erase(nodep);
        if (m_sizeSolvep)
            m_sizeSolvep->refs.named.insert(m_sizeArrays.begin(), m_sizeArrays.end());
        for (AstNodeExpr* const fromp : nullCheckFromps) {
            FileLine* const flp = fromp->fileline();
            nodep->addHereThisAsNext(new AstStmtExpr{flp, new AstNullCheck{flp, fromp}});
        }
        nodep->replaceWith(stmtp);
        VL_DO_DANGLING(nodep->deleteTree(), nodep);
        // Iterative constraints are solved after the size constraints (IEEE 1800-2023
        // 18.5.8.1), so the size retry leaves out one iterating over a sized array, when the
        // sizes it names are those of the arrays it reads
        m_elemArrays.insert(m_foreachArrays.begin(), m_foreachArrays.end());
        const bool afterSizes
            = (m_iterates || !m_foreachArrays.empty()) && !m_plainSelect
              && std::all_of(m_sizeArrays.begin(), m_sizeArrays.end(),
                             [&](AstVar* varp) { return m_elemArrays.count(varp) != 0; })
              && std::all_of(m_elemArrays.begin(), m_elemArrays.end(), elementsAfterSizes);
        if (afterSizes && method == VCMethod::RANDOMIZER_SOFT) {
            if (m_sizeSolvep) m_sizeSolvep->refs.softLeftOut = true;
        } else if (afterSizes) {
            if (m_sizeSolvep) m_sizeSolvep->refs.hardLeftOut = true;
            FileLine* const fl = stmtp->fileline();
            AstCMethodHard* const markp = new AstCMethodHard{
                fl,
                new AstVarRef{fl, VN_AS(m_genp->user2p(), NodeModule), m_genp, VAccess::READWRITE},
                VCMethod::RANDOMIZER_AFTER_SIZES};
            markp->dtypeSetVoid();
            stmtp->addNextHere(markp->makeStmt());
        } else if (m_sizeSolvep && !sizeDomain) {
            m_sizeSolvep->refs.kept.insert(m_sizeArrays.begin(), m_sizeArrays.end());
        }
    }
    void visit(AstDynArraySel* nodep) override { visitElementSel(nodep); }
    void visit(AstQueueSel* nodep) override {
        if (!nodep->fromBack()) {
            visitElementSel(nodep);
            return;
        }
        if (nodep->user1()) {
            nodep->v3warn(CONSTRAINTIGN,
                          "Unsupported: randomizing this expression, treating as state");
            nodep->user1(false);
        }
        editRuntimeFormat(nodep);
    }
    void visit(AstCMethodHard* nodep) override {
        if (editFormat(nodep)) return;
        FileLine* const fl = nodep->fileline();
        VL_RESTORER_COPY(m_foreachArrays);

        if (nodep->method() == VCMethod::ARRAY_ANY) {
            // Whether the condition holds for an element, OR-ed over the elements at run time
            AstNodeExpr* const condp = nodep->pinsp()->unlinkFrBack();
            AstVar* const oldIdxp = VN_AS(nodep->pinsp(), VarRef)->varp();
            AstVar* const idxVarp = oldIdxp->cloneTree(false);
            condp->foreach([&](AstVarRef* refp) {
                if (refp->varp() == oldIdxp) refp->varp(idxVarp);
            });
            AstVar* const textVarp = newTextVarp(nodep);
            AstStmtExpr* const appendp
                = newTermAppendp(fl, textVarp, VN_AS(iterateSubtreeReturnEdits(condp), NodeExpr));
            AstForeachHeader* const headerp
                = new AstForeachHeader{fl, nodep->fromp()->unlinkFrBack(), idxVarp};
            nodep->replaceWith(newTextBuildp(fl, textVarp, "",
                                             new AstForeach{fl, headerp, appendp},
                                             newTextApplyp(fl, textVarp, "bvor", "#b0")));
            VL_DO_DANGLING(nodep->deleteTree(), nodep);
            return;
        }

        if (nodep->method() == VCMethod::ARRAY_INSIDE) {
            markIterated(nodep->fromp());
            const bool randArr = nodep->fromp()->user1();

            const AstNodeDType* const arrDtp = nodep->fromp()->dtypep()->skipRefp();
            AstNodeDType* idxDtp;
            if (const AstAssocArrayDType* const adtp = VN_CAST(arrDtp, AssocArrayDType)) {
                idxDtp = adtp->keyDTypep();
            } else if (VN_IS(arrDtp, WildcardArrayDType)) {
                idxDtp = nodep->findStringDType();
            } else {
                idxDtp = nodep->findIntDType();
            }
            AstVar* const newVarp = new AstVar{fl, VVarType::BLOCKTEMP, "__Vinside", idxDtp};
            AstNodeExpr* const idxRefp = new AstVarRef{nodep->fileline(), newVarp, VAccess::READ};
            AstForeachHeader* const headerp
                = new AstForeachHeader{fl, nodep->fromp()->cloneTreePure(false), newVarp};
            AstNodeExpr* const selp
                = newSel(nodep->fileline(), nodep->fromp()->unlinkFrBack(), idxRefp);
            selp->user1(randArr);
            AstNode* const itemp = new AstEq{fl, selp, nodep->pinsp()->unlinkFrBack()};
            itemp->user1(true);

            AstVar* const textVarp = newTextVarp(nodep);
            AstStmtExpr* const appendp
                = newTermAppendp(fl, textVarp, VN_AS(iterateSubtreeReturnEdits(itemp), NodeExpr));
            nodep->replaceWith(newTextBuildp(fl, textVarp, "",
                                             new AstForeach{fl, headerp, appendp},
                                             newTextApplyp(fl, textVarp, "bvor", "#b0")));
            VL_DO_DANGLING(nodep->deleteTree(), nodep);
            return;
        }

        // Array reduction methods (sum, product, and, or, xor)
        if (nodep->method() == VCMethod::ARRAY_R_SUM
            || nodep->method() == VCMethod::ARRAY_R_PRODUCT
            || nodep->method() == VCMethod::ARRAY_R_AND || nodep->method() == VCMethod::ARRAY_R_OR
            || nodep->method() == VCMethod::ARRAY_R_XOR) {
            markIterated(nodep->fromp());
            AstWith* const withp = nodep->withp();

            // For 'with' clause: check array size limit and item.index support
            if (withp) {
                if (AstUnpackArrayDType* const adtypep
                    = VN_CAST(nodep->fromp()->dtypep()->skipRefp(), UnpackArrayDType)) {
                    const int arraySize = adtypep->elementsConst();
                    if (arraySize > v3Global.opt.constraintArrayLimit()) {
                        nodep->v3warn(CONSTRAINTIGN,
                                      "Constraint array reduction ignored (array size "
                                          + cvtToStr(arraySize)
                                          + " exceeds --constraint-array-limit of "
                                          + cvtToStr(v3Global.opt.constraintArrayLimit())
                                          + "), treating as state");
                        nodep->user1(false);
                        if (editFormat(nodep)) return;
                        nodep->v3fatalSrc("Method not handled in constraints? " << nodep);
                        return;
                    }
                }
            }

            // For without 'with' clause: need random array for variable registration
            const bool hasRandomArray = nodep->fromp()->user1();
            if (!withp && !hasRandomArray) {
                // No 'with' clause and not a random array - can't handle
                nodep->v3warn(CONSTRAINTIGN,
                              "Unsupported: randomizing this expression, treating as state");
                nodep->user1(false);
                if (editFormat(nodep)) return;
                nodep->v3fatalSrc("Method not handled in constraints? " << nodep);
                return;
            }
            if (nodep->fromp()->exists(
                    [&](const AstVarRef* refp) { return m_reduceVarps.count(refp->varp()); })) {
                nodep->v3warn(
                    E_UNSUPPORTED,
                    "Unsupported: Reduction over an item of a reduction in a constraint");
                return;
            }
            const AstVarRef* const reducedRefp = VN_CAST(nodep->fromp(), VarRef);
            if (!reducedRefp) {
                // Non-dynamic subarrays and member arrays are handled in other parts of code
                nodep->v3warn(CONSTRAINTIGN, "Unsupported: Array reduction constraint on dynamic "
                                             "array inside array or struct");
                return;
            }
            if (VN_IS(nodep->fromp()->dtypep()->skipRefp(), WildcardArrayDType)) {
                // Reported when randomize() runs, as a call in code that never runs is legal
                AstDisplay* const dispp = new AstDisplay{
                    fl, VDisplayType::DT_WRITE,
                    "%%Error: Unsupported: Array reduction constraint on wildcard associative "
                    "array\n",
                    nullptr, nullptr};
                AstBegin* const blockp = new AstBegin{fl, "", dispp, true};
                blockp->addStmtsp(new AstStop{fl, true});
                const std::string zero = "#b" + std::string(nodep->width(), '0');
                nodep->replaceWith(new AstSFormatF{
                    fl, "%s", false,
                    new AstExprStmt{fl, blockp, new AstConst{fl, AstConst::String{}, zero}}});
                VL_DO_DANGLING(pushDeletep(nodep), nodep);
                return;
            }

            // Create loop variable and header
            // Driven by the loop, which is lowered after undriven variables are checked
            FileLine* const varFlp = new FileLine{fl};
            varFlp->warnOff(V3ErrorCode::UNDRIVEN, true);
            AstVar* const loopVarp
                = new AstVar{varFlp, VVarType::BLOCKTEMP, m_uniqueNames.get("__Vreduce"),
                             nodep->findIntDType()};
            m_reduceVarps.emplace(loopVarp);
            AstForeachHeader* const headerp
                = new AstForeachHeader{fl, nodep->fromp()->cloneTreePure(false), loopVarp};

            // Determine SMT operation and compute identity elements
            const char* smtOp = nullptr;
            std::string identity;
            if (withp) {
                // For 'with' clause: use binary format, compute from result width
                const int width = nodep->dtypep()->width();
                if (nodep->method() == VCMethod::ARRAY_R_SUM) {
                    smtOp = "bvadd";
                    identity = "#b" + std::string(width, '0');
                } else if (nodep->method() == VCMethod::ARRAY_R_PRODUCT) {
                    smtOp = "bvmul";
                    identity = (width > 0) ? "#b" + std::string(width - 1, '0') + "1" : "#b0";
                } else if (nodep->method() == VCMethod::ARRAY_R_AND) {
                    smtOp = "bvand";
                    identity = "#b" + std::string(width, '1');
                } else if (nodep->method() == VCMethod::ARRAY_R_OR) {
                    smtOp = "bvor";
                    identity = "#b" + std::string(width, '0');
                } else {  // ARRAY_R_XOR
                    smtOp = "bvxor";
                    identity = "#b" + std::string(width, '0');
                }
            } else {
                // For without 'with' clause: use hex format, compute from element width
                AstVarRef* const arrRefp = VN_CAST(nodep->fromp(), VarRef);
                UASSERT_OBJ(arrRefp, nodep, "Array reduction in constraint has non-VarRef source");
                AstVar* const arrVarp = arrRefp->varp();
                AstNodeDType* elemDtp = arrVarp->dtypep()->skipRefp()->subDTypep();
                const int elemWidth = elemDtp->width();
                const int hexDigits = (elemWidth + 3) / 4;
                // Keeps substring matching where the solver text of an empty array's value
                // (wider than an element) is not exact
                if (hexDigits * 4 != elemWidth) m_constraintMatchByText = true;

                // The zero of an empty array that no size() constrains, exact in a hard constraint
                const bool exactZero = elemWidth % 4 && !m_inSoft && !m_sizedVarps.count(arrVarp);
                const std::string zeroIdentity = exactZero ? "#b" + std::string(elemWidth, '0')
                                                           : "#x" + std::string(hexDigits, '0');
                const std::string oneIdentity = "#x" + std::string(hexDigits - 1, '0') + "1";
                const std::string allOnesIdentity = "#x" + std::string(hexDigits, 'f');

                if (nodep->method() == VCMethod::ARRAY_R_SUM) {
                    smtOp = "bvadd";
                    identity = zeroIdentity;
                } else if (nodep->method() == VCMethod::ARRAY_R_PRODUCT) {
                    smtOp = "bvmul";
                    identity = oneIdentity;
                } else if (nodep->method() == VCMethod::ARRAY_R_AND) {
                    smtOp = "bvand";
                    identity = allOnesIdentity;
                } else if (nodep->method() == VCMethod::ARRAY_R_OR) {
                    smtOp = "bvor";
                    identity = zeroIdentity;
                } else {  // ARRAY_R_XOR
                    smtOp = "bvxor";
                    identity = zeroIdentity;
                }
            }

            // Build loop body based on whether we have a 'with' clause
            AstVar* const textVarp = newTextVarp(nodep);
            AstNodeStmt* bodyp;
            if (withp) {
                // With 'with' clause: evaluate expression for each element
                const bool randArr = nodep->fromp()->user1();
                const AstVar* const arrVarp = VN_AS(nodep->fromp(), VarRef)->varp();
                bool itemsOnly = true;
                const SolverWithTermVisitor term{nodep};
                const bool marksAll
                    = m_withMarksAll || !m_classp || !term.readsValues()
                      || SolverWithTermVisitor::anyIn(term.stateVarps(), m_withSolvedVars);
                VL_RESTORER(m_reduceArrayp);
                VL_RESTORER(m_reduceIdxp);
                m_reduceArrayp = reducedRefp->varp();
                m_reduceIdxp = loopVarp;
                // The loop variable is the declared index; the 'with' index argument takes the
                // storage index, as does the element select (unpacked selects are zero-based)
                AstNodeExpr* idxRefp = new AstVarRef{fl, loopVarp, VAccess::READ};
                const AstNodeDType* const fromDtp = nodep->fromp()->dtypep()->skipRefp();
                const AstUnpackArrayDType* const unpackDtp = VN_CAST(fromDtp, UnpackArrayDType);
                // The index of a keyed array, and in a std::randomize(), keeps its type, so
                // solver-variable terms keep the existing index width
                const bool keyIndex = !m_classp || VN_IS(fromDtp, AssocArrayDType);
                if (unpackDtp && unpackDtp->lo()) {
                    AstConst* const lop = new AstConst{fl, AstConst::WidthedValue{}, 32,
                                                       static_cast<uint32_t>(unpackDtp->lo())};
                    lop->dtypeSetInt();
                    idxRefp = new AstSub{fl, idxRefp, lop};
                    idxRefp->dtypeSetInt();
                }
                AstNodeExpr* const elemSelp
                    = newSel(fl, nodep->fromp()->unlinkFrBack(), idxRefp->cloneTree(false));
                elemSelp->user1(randArr);

                // Get the result width for the reduction
                const int resultWidth = nodep->dtypep()->width();
                const VSigning resultSigning = nodep->dtypep()->numeric();

                AstNode* perElemExprp = withp->exprp()->cloneTreePure(false);
                if (AstLambdaArgRef* const rootRefp = VN_CAST(perElemExprp, LambdaArgRef)) {
                    if (rootRefp->index()) {
                        // item.index at root -> replace with storage index, adjust width
                        itemsOnly = false;
                        perElemExprp = adjustWidth(fl, idxRefp->cloneTree(false), resultWidth,
                                                   resultSigning);
                    } else {
                        // item at root -> replace with array element
                        perElemExprp = elemSelp->cloneTreePure(false);
                    }
                    VL_DO_DANGLING(rootRefp->deleteTree(), rootRefp);
                } else {
                    // Terms on solver variables, and a std::randomize(), substitute the arguments
                    // of a nested 'with' too, as the variables they read are solved freely
                    std::vector<AstLambdaArgRef*> refps;
                    if (m_classp && !marksAll) {
                        refps = withp->argRefps(perElemExprp);
                    } else {
                        // The declarations of a nested 'with' are not reads of an argument
                        std::unordered_set<const AstNode*> declps;
                        perElemExprp->foreach([&](const AstWith* nestedp) {
                            declps.emplace(nestedp->indexArgRefp());
                            declps.emplace(nestedp->valueArgRefp());
                        });
                        perElemExprp->foreach([&](AstLambdaArgRef* refp) {
                            if (!declps.count(refp)) refps.push_back(refp);
                        });
                    }
                    for (AstLambdaArgRef* refp : refps) {
                        if (refp->index()) {
                            // item.index -> replace with storage index, adjust width; terms kept
                            // on solver variables keep its truncation to a narrower result
                            itemsOnly = false;
                            AstNodeExpr* const loopRefp = idxRefp->cloneTree(false);
                            AstNode* const replacementp
                                = !marksAll ? adjustWidth(fl, loopRefp, refp->width(),
                                                          refp->dtypep()->numeric())
                                  : keyIndex
                                      ? adjustWidth(fl, loopRefp, resultWidth, resultSigning)
                                      : adjustWidth(fl, loopRefp,
                                                    std::min(resultWidth, refp->width()),
                                                    refp->dtypep()->numeric());
                            refp->replaceWith(replacementp);
                        } else {
                            // item -> replace with array element
                            refp->replaceWith(elemSelp->cloneTreePure(false));
                        }
                        VL_DO_DANGLING(pushDeletep(refp), refp);
                    }
                }
                VL_DO_DANGLING(elemSelp->deleteTree(), elemSelp);
                VL_DO_DANGLING(idxRefp->deleteTree(), idxRefp);

                // enum-literal folding pass already ran -- re-fold the literals.
                perElemExprp = V3Const::constifyEdit(perElemExprp);

                perElemExprp->foreach([&](const AstNodeVarRef* vrefp) {
                    if (vrefp->varp() != loopVarp && vrefp->varp() != arrVarp) itemsOnly = false;
                });
                if (marksAll) {
                    perElemExprp->foreach([&](AstNode* nodep) {
                        const AstNodeVarRef* const vrefp = VN_CAST(nodep, NodeVarRef);
                        if (!VN_IS(nodep, Const) && !(vrefp && vrefp->varp() == loopVarp)) {
                            nodep->user1(true);
                        }
                    });
                } else {
                    SolverWithMarkVisitor{perElemExprp};
                }

                // Apply the operator to the text so far and the element's term
                AstNodeExpr* const openp = new AstConcatN{
                    fl, new AstConst{fl, AstConst::String{}, "(" + std::string{smtOp} + " "},
                    new AstVarRef{fl, textVarp, VAccess::READ}};
                bodyp = new AstAssign{
                    fl, new AstVarRef{fl, textVarp, VAccess::WRITE},
                    new AstConcatN{fl, openp, new AstConst{fl, AstConst::String{}, " "}}};
                VL_RESTORER(m_reduceItemVarp);
                m_reduceItemVarp = itemsOnly ? loopVarp : nullptr;
                {
                    VL_RESTORER(m_withMarksAll);
                    m_withMarksAll = marksAll;
                    bodyp->addNext(newTextAppendp(
                        fl, textVarp, VN_AS(iterateSubtreeReturnEdits(perElemExprp), NodeExpr)));
                }
                bodyp->addNext(
                    newTextAppendp(fl, textVarp, new AstConst{fl, AstConst::String{}, ")"}));
            } else {
                // Without 'with' clause: register each element as solver variable
                AstVarRef* const arrRefp = VN_CAST(nodep->fromp(), VarRef);
                AstVar* const arrVarp = arrRefp->varp();
                const std::string smtArrayName = SmtUtil::varName(arrVarp->name());
                AstNodeDType* const elemDtp = arrVarp->dtypep()->skipRefp()->subDTypep();
                const int elemWidth = elemDtp->width();
                AstNodeModule* const arrModulep = VN_AS(arrVarp->user2p(), NodeModule);
                AstNodeModule* const genModulep = VN_AS(m_genp->user2p(), NodeModule);
                arrVarp->user3(true);

                // Add write_var call to init task
                AstNodeExpr* const arrVarNamep
                    = new AstCExpr{fl, AstCExpr::Pure{}, "\"" + smtArrayName + "\"", elemWidth};
                AstCMethodHard* const writeVarCallp
                    = new AstCMethodHard{fl, new AstVarRef{fl, genModulep, m_genp, VAccess::READ},
                                         VCMethod::RANDOMIZER_WRITE_VAR};
                writeVarCallp->addPinsp(new AstVarRef{fl, arrModulep, arrVarp, VAccess::READ});
                writeVarCallp->addPinsp(
                    new AstConst{fl, AstConst::Unsized64{}, static_cast<uint64_t>(elemWidth)});
                writeVarCallp->addPinsp(arrVarNamep);
                const uint32_t unpackedDims = arrVarp->dtypep()->dimensions(false).second;
                UASSERT_OBJ(unpackedDims == 1, arrVarp, "Array isn't 1-D");
                writeVarCallp->addPinsp(new AstConst{fl, 1});  // Dimension

                const RandomizeMode randMode = {.asUQuad = arrVarp->user1()};
                if (randMode.usesMode) {
                    writeVarCallp->addPinsp(
                        new AstConst{fl, AstConst::Unsized64{}, randMode.index});
                }
                writeVarCallp->dtypeSetVoid();
                AstBegin* initp = m_inlineInitBlockp;
                if (!initp) {
                    AstNodeFTask* const taskp
                        = VN_AS(m_memberMap.findMember(arrModulep, "new"), NodeFTask);
                    UASSERT_OBJ(taskp, arrModulep, "No new() in class");
                    initp = newInitBlockp(taskp);
                }
                initp->addStmtsp(writeVarCallp->makeStmt());

                // Create solver constraints
                AstSFormatF* const idxFormatp = new AstSFormatF{
                    fl, "#x%08x", false, new AstVarRef{fl, loopVarp, VAccess::READ}};
                iterateChildren(nodep);
                AstSFormatF* const varNamep
                    = createSolverArrDerefp(fl, nodep->fromp()->unlinkFrBack(), idxFormatp);

                bodyp = newTermAppendp(fl, textVarp, varNamep);
            }

            // Build final expression
            AstForeach* const foreachp = new AstForeach{fl, headerp, bodyp};
            if (withp) {
                // For 'with' clause: the nested operator terms, built from the identity
                nodep->replaceWith(newTextBuildp(fl, textVarp, identity, foreachp,
                                                 new AstVarRef{fl, textVarp, VAccess::READ}));
            } else {
                // For without 'with' clause: the operator applied to the element terms
                nodep->replaceWith(newTextBuildp(fl, textVarp, "", foreachp,
                                                 newTextApplyp(fl, textVarp, smtOp, identity)));
            }
            VL_DO_DANGLING(nodep->deleteTree(), nodep);
            return;
        }

        // We've handled DYN_SIZE already if they should be randomized
        if (nodep->method() == VCMethod::DYN_SIZE || nodep->method() == VCMethod::ASSOC_SIZE) {
            AstNodeExpr* nodeExprp = nodep->fromp();
            // Check if it is a pure chain of MemberRef ended with VarRef
            // if not throw warning
            while (VN_IS(nodeExprp, MemberRef)) {
                nodeExprp = VN_AS(nodeExprp, MemberRef)->fromp();
            }
            if (VN_IS(nodeExprp, VarRef)) {
                nodep->replaceWith(getConstFormat(nodep->cloneTreePure(false)));
                VL_DO_DANGLING(nodep->deleteTree(), nodep);
                return;
            }
        }

        nodep->v3warn(CONSTRAINTIGN,
                      "Unsupported: randomizing this expression, treating as state");
        nodep->user1(false);

        if (editFormat(nodep)) return;
        nodep->v3fatalSrc("Method not handled in constraints? " << nodep);
    }
    void visit(AstNodeFTaskRef* nodep) override {
        if (editFormat(nodep)) return;

        AstFunc* const funcp = VN_CAST(nodep->taskp(), Func);
        if (!funcp) {
            // Tasks have no return value and can't appear in expressions.
            // Parser rejects this, so reaching here indicates a compiler bug.
            nodep->v3fatalSrc("Unexpected task call in constraint expression");
            return;
        }

        AstNodeExpr* const retExprp = extractReturnExpr(funcp);
        if (!retExprp) {
            nodep->v3warn(CONSTRAINTIGN,
                          "Unsupported: complex function in constraint, treating as state");
            nodep->user1(false);
            if (editFormat(nodep)) return;
            return;
        }

        // Map formal parameters to actual arguments using V3Task infrastructure
        const V3TaskConnects tconnects
            = V3Task::taskConnects(nodep, funcp->declsp(), nullptr, false);

        // Clone return expression, substitute params with args.
        // Track the root via a local pointer: when the root itself is a VarRef to a port
        // (e.g. body `F = d;`), the cloned root has no back pointer, so foreach's
        // replaceWith would trip the "no back" assertion -- substitute the root pointer
        // directly instead.
        AstNodeExpr* inlinedp = retExprp->cloneTreePure(false);
        for (const auto& tconnect : tconnects) {
            const AstVar* const portp = tconnect.first;
            AstArg* const argp = tconnect.second;
            if (!argp || !argp->exprp()) continue;
            if (AstVarRef* const rootRefp = VN_CAST(inlinedp, VarRef)) {
                if (rootRefp->varp() == portp) {
                    inlinedp = argp->exprp()->cloneTreePure(false);
                    VL_DO_DANGLING(rootRefp->deleteTree(), rootRefp);
                    continue;
                }
            }
            inlinedp->foreach([&](AstVarRef* refp) {
                if (refp->varp() == portp) {
                    refp->replaceWith(argp->exprp()->cloneTreePure(false));
                    VL_DO_DANGLING(refp->deleteTree(), refp);
                }
            });
        }

        inlinedp->dtypep(nodep->dtypep());
        propagateUser1InlineRecurse(inlinedp);
        if (m_positives.count(nodep)) markPositive(inlinedp);
        nodep->replaceWith(inlinedp);
        VL_DO_DANGLING(pushDeletep(nodep), nodep);
        iterate(inlinedp);
    }
    // Statements among the items need no lowering: the hoisted conditional disable-softs, the
    // registrations of a foreach body, and those that earlier items were lowered to
    void visit(AstNodeStmt* nodep) override {}
    void visit(AstNodeExpr* nodep) override {
        if (editFormat(nodep)) return;
        nodep->v3fatalSrc(
            "Visit function missing? Constraint function missing for math node: " << nodep);
    }
    void visit(AstNode* nodep) override {
        nodep->v3fatalSrc(
            "Visit function missing? Constraint function missing for node: " << nodep);
    }

    // Build the runtime statement that calls RANDOMIZER_DISABLE_SOFT on the
    // variable referenced by the given AstConstraintExpr.  Parser enforces
    // constraint_primary operand (verilog.y, IEEE 1800-2023 18.5.13).
    AstNodeStmt* buildDisableSoftCallStmt(AstConstraintExpr* nodep) {
        std::string varName;
        if (const AstNodeVarRef* const vrefp = VN_CAST(nodep->exprp(), NodeVarRef)) {
            varName = SmtUtil::varName(vrefp->name());
        } else if (const AstMemberRef* const memberRefp = VN_CAST(nodep->exprp(), MemberRef)) {
            varName = SmtUtil::varName(memberRefp->name());
        } else {
            nodep->exprp()->v3warn(
                E_UNSUPPORTED, "Unsupported: disable soft of an element, member or bit select");
        }
        const AstVar* const varp = randPathVarp(nodep->exprp());
        AstCMethodHard* const callp = new AstCMethodHard{
            nodep->fileline(),
            new AstVarRef{nodep->fileline(), VN_AS(m_genp->user2p(), NodeModule), m_genp,
                          VAccess::READWRITE},
            varp ? VCMethod::RANDOMIZER_DISABLE_SOFT_VAR : VCMethod::RANDOMIZER_DISABLE_SOFT,
            new AstConst{nodep->fileline(), AstConst::String{}, varName}};
        callp->dtypeSetVoid();
        // A rand variable is matched by its declaration, with its size variable
        if (varp) callp->addPinsp(new AstConst{nodep->fileline(), softVarId(varp)});
        const AstVar* const sizeVarp = varp ? VN_CAST(varp->user4p(), Var) : nullptr;
        if (sizeVarp) callp->addPinsp(new AstConst{nodep->fileline(), softVarId(sizeVarp)});
        return callp->makeStmt();
    }

    // Pre-pass: for every AstConstraintExpr(isDisableSoft) nested inside an
    // AstConstraintIf subtree (any depth), return a list of runtime AstIf
    // statements `if (accumulated_cond) randomizer.disable_soft(var);` where
    // accumulated_cond AND-folds the enclosing then/else branch conditions.
    // The original ConstraintExpr is replaced with `1'b1` so editSingle()
    // folds the surrounding boolean cleanly.  Caller appends the returned
    // list to the constraint-items chain; that chain becomes the setup task
    // body, which runs before the solver on every randomize() call -- giving
    // disable-soft real conditional semantics per IEEE 1800-2023 18.5.13.
    AstNode* extractConditionalDisableSofts(AstNode* itemsp, AstNodeExpr* outerCondp) {
        AstNode* hoistListp = nullptr;
        for (AstNode* const stmtp : VNList<AstNode>{itemsp}) {
            if (AstConstraintIf* const ifp = VN_CAST(stmtp, ConstraintIf)) {
                FileLine* const fl = ifp->fileline();
                // then branch: accumulated = outer && this.cond
                AstNodeExpr* const thenCondp
                    = outerCondp ? static_cast<AstNodeExpr*>(
                                       new AstLogAnd{fl, outerCondp->cloneTreePure(false),
                                                     ifp->condp()->cloneTreePure(false)})
                                 : ifp->condp()->cloneTreePure(false);
                if (AstNode* const thenHoistp
                    = extractConditionalDisableSofts(ifp->thensp(), thenCondp)) {
                    hoistListp
                        = hoistListp ? AstNode::addNext(hoistListp, thenHoistp) : thenHoistp;
                }
                VL_DO_DANGLING(thenCondp->deleteTree(), thenCondp);
                if (ifp->elsesp()) {
                    // else branch: accumulated = outer && !this.cond
                    AstNodeExpr* const notInnerp
                        = new AstLogNot{fl, ifp->condp()->cloneTreePure(false)};
                    AstNodeExpr* const elseCondp
                        = outerCondp ? static_cast<AstNodeExpr*>(new AstLogAnd{
                                           fl, outerCondp->cloneTreePure(false), notInnerp})
                                     : notInnerp;
                    if (AstNode* const elseHoistp
                        = extractConditionalDisableSofts(ifp->elsesp(), elseCondp)) {
                        hoistListp
                            = hoistListp ? AstNode::addNext(hoistListp, elseHoistp) : elseHoistp;
                    }
                    VL_DO_DANGLING(elseCondp->deleteTree(), elseCondp);
                }
            } else if (AstConstraintExpr* const exprp = VN_CAST(stmtp, ConstraintExpr)) {
                if (exprp->isDisableSoft() && outerCondp) {
                    FileLine* const fl = exprp->fileline();
                    AstIf* const hoistIfp = new AstIf{fl, outerCondp->cloneTreePure(false),
                                                      buildDisableSoftCallStmt(exprp), nullptr};
                    hoistListp = hoistListp ? AstNode::addNext(hoistListp,
                                                               static_cast<AstNode*>(hoistIfp))
                                            : static_cast<AstNode*>(hoistIfp);
                    // Replace in-tree disable-soft with a no-op boolean
                    // constraint so editSingle() folds cleanly.
                    AstConstraintExpr* const truep
                        = new AstConstraintExpr{fl, new AstConst{fl, AstConst::BitTrue{}}};
                    exprp->replaceWith(truep);
                    VL_DO_DANGLING(exprp->deleteTree(), exprp);
                }
            }
            // foreach/unique bodies are left untouched: disable-soft inside
            // a foreach would need per-iteration condition support, and
            // unique cannot legally contain disable-soft.
        }
        return hoistListp;
    }

public:
    // CONSTRUCTORS
    explicit ConstraintExprVisitor(AstClass* classp, VMemberMap& memberMap, AstNode* nodep,
                                   AstBegin* inlineInitp, AstVar* genp, AstVar* randModeVarp,
                                   std::set<std::string>& writtenVars,
                                   std::unordered_map<const AstVar*, uint32_t>& softVarIds,
                                   const std::unordered_set<const AstVar*>& sizedVarps,
                                   const std::unordered_set<const AstVar*>& withSolvedVars,
                                   uint32_t* uniqueConstraintIdp, V3UniqueNames& uniqueNames,
                                   const RandModeVars& modeVars,
                                   AstNodeFTask* memberrefInitTaskp = nullptr,
                                   VInsertionSet<AstVar*>* sizeConstrainedArraysp = nullptr,
                                   AstNodeFTask* prepareConstrainedArraysp = nullptr,
                                   const std::unordered_set<const AstVar*>* classSizedArraysp
                                   = nullptr,
                                   SizeSolveInfo* sizeSolvep = nullptr)
        : m_modeVars{modeVars}
        , m_classp{classp}
        , m_inlineInitBlockp{inlineInitp}
        , m_memberrefInitTaskp{memberrefInitTaskp}
        , m_genp{genp}
        , m_randModeVarp{randModeVarp}
        , m_memberMap{memberMap}
        , m_writtenVars{writtenVars}
        , m_softVarIds{softVarIds}
        , m_sizedVarps{sizedVarps}
        , m_withSolvedVars{withSolvedVars}
        , m_sizeConstrainedArraysp{sizeConstrainedArraysp}
        , m_sizeSolvep{sizeSolvep}
        , m_prepareConstrainedArraysp{prepareConstrainedArraysp}
        , m_classSizedArraysp{classSizedArraysp}
        , m_uniqueConstraintIdp{uniqueConstraintIdp}
        , m_uniqueNames{uniqueNames} {
        // Pre-pass before SMT lowering: extract conditional disable-soft
        // directives as runtime AstIf statements and append them to the
        // constraint-items chain so they reach the setup task body.  The SMT
        // visitor skips these via visit(AstNodeStmt) above.
        if (AstNode* const hoistListp
            = nodep ? extractConditionalDisableSofts(nodep, nullptr) : nullptr) {
            nodep->addNext(hoistListp);
        }
        iterateAndNextNull(nodep);
        UASSERT(!m_elementsExistp, "Array element read outside a constraint item");
    }
};

//######################################################################
// Whether every element read in a std::randomize() with-clause stays in bounds once argument
// sizes are fixed; the solver does not read out-of-bounds elements as 0 (IEEE 1800-2023 7.4.6).
// Also whether the clause has no side effects, as resizing evaluates it more than once.

class StdRandomizeIndexBoundsVisitor final : public VNVisitorConst {
    // STATE
    // Foreach variable -> the array it iterates and the dimension it indexes
    std::unordered_map<const AstVar*, std::pair<const AstVar*, int>> m_loopDims;
    bool m_inBounds = true;  // No read found that may be out of bounds
    bool m_pure = true;  // No expression with side effects
    // Arrays read at a constant index of their outer dynamic dimension, with that index
    std::vector<std::pair<AstVar*, uint32_t>> m_sizeChecks;

    // METHODS
    // The array variable an expression selects from, and the number of selects applied
    static const AstVar* selectedVarp(const AstNodeExpr* exprp, int& depth) {
        depth = 0;
        while (const AstNodeSel* const selp = VN_CAST(exprp, NodeSel)) {
            exprp = selp->fromp();
            ++depth;
        }
        const AstNodeVarRef* const refp = VN_CAST(exprp, NodeVarRef);
        return refp ? refp->varp() : nullptr;
    }
    // Whether the index is a foreach variable over the same array dimension
    bool isLoopIndex(const AstNodeSel* nodep) const {
        int depth = 0;
        const AstVar* const arrVarp = selectedVarp(nodep->fromp(), depth);
        const AstNodeExpr* indexp = nodep->bitp();
        // A bit select of an index, as in its narrowing to a fixed dimension's width, is at most
        // the index, so it keeps an in-bounds value, also when zero extended to that width
        if (const AstExtend* const extendp = VN_CAST(indexp, Extend)) indexp = extendp->lhsp();
        const AstSel* const narrowp = VN_CAST(indexp, Sel);
        if (narrowp && VN_IS(nodep->fromp()->dtypep()->skipRefp(), UnpackArrayDType)) {
            indexp = narrowp->fromp();
        }
        const AstNodeVarRef* const refp = VN_CAST(indexp, NodeVarRef);
        if (!refp || !arrVarp) return false;
        const auto it = m_loopDims.find(refp->varp());
        return it != m_loopDims.end() && it->second.first == arrVarp && it->second.second == depth;
    }

    // VISITORS
    void visit(AstConstraintForeach* nodep) override {
        int depth = 0;
        const AstVar* const arrVarp = selectedVarp(nodep->headerp()->fromp(), depth);
        for (const AstNode* const elemp : nodep->headerp()->elementspList()) {
            if (const AstVar* const varp = VN_CAST(elemp, Var)) {
                m_loopDims.emplace(varp, std::make_pair(arrVarp, depth));
            }
            ++depth;
        }
        iterateChildrenConst(nodep);
    }
    void visit(AstNodeSel* nodep) override {
        iterateChildrenConst(nodep);
        if (!nodep->fromp()->user1() && !nodep->bitp()->user1()) return;
        if (isLoopIndex(nodep)) return;
        // A constant into a fixed dimension is already narrowed, so only a dynamic outer
        // dimension keeps it, and it is checked against the size at run time
        const AstConst* const constp = VN_CAST(nodep->bitp(), Const);
        AstNodeVarRef* const arrRefp = VN_CAST(nodep->fromp(), NodeVarRef);
        const AstNodeDType* const dtypep = nodep->fromp()->dtypep()->skipRefp();
        if (constp && constp->num().fitsInUInt() && arrRefp
            && (VN_IS(dtypep, DynArrayDType) || VN_IS(dtypep, QueueDType))) {
            m_sizeChecks.emplace_back(arrRefp->varp(), constp->toUInt());
            return;
        }
        m_inBounds = false;
    }
    void visit(AstSel* nodep) override {
        iterateChildrenConst(nodep);
        if (nodep->lsbp()->user1()) m_inBounds = false;
    }
    // A call is never admitted: the purity check does not follow virtual dispatch
    void visit(AstNodeFTaskRef*) override { m_pure = false; }
    void visit(AstNodeExpr* nodep) override {
        if (!nodep->isPure()) m_pure = false;
        iterateChildrenConst(nodep);
    }
    void visit(AstNode* nodep) override { iterateChildrenConst(nodep); }

public:
    // CONSTRUCTORS
    explicit StdRandomizeIndexBoundsVisitor(AstNode* itemsp) { iterateAndNextConstNull(itemsp); }

    // METHODS
    bool inBounds() const { return m_inBounds; }
    bool pure() const { return m_pure; }
    // Run-time check, after the resize, that every constant read is in bounds
    AstNodeExpr* newInBoundsp(FileLine* fl) const {
        AstNodeExpr* condp = new AstConst{fl, AstConst::BitTrue{}};
        for (const std::pair<AstVar*, uint32_t>& check : m_sizeChecks) {
            AstCMethodHard* const sizep = new AstCMethodHard{
                fl, new AstVarRef{fl, check.first, VAccess::READ}, VCMethod::DYN_SIZE};
            sizep->dtypeSetUInt32();
            AstLt* const ltp = new AstLt{fl, new AstConst{fl, check.second}, sizep};
            ltp->dtypeSetBit();
            condp = new AstLogAnd{fl, condp, ltp};
            condp->dtypeSetBit();
        }
        return condp;
    }
};

//######################################################################
// Replace the size of each array that has a size variable with that variable

class StdRandomizeSizeVarVisitor final : public VNVisitor {
    // VISITORS
    void visit(AstCMethodHard* nodep) override {
        const AstVarRef* const refp = VN_CAST(nodep->fromp(), VarRef);
        if (nodep->method() != VCMethod::DYN_SIZE || !refp || !refp->varp()->user4p()) {
            iterateChildren(nodep);
            return;
        }
        AstVarRef* const sizeRefp
            = new AstVarRef{nodep->fileline(), VN_AS(refp->varp()->user4p(), Var), VAccess::READ};
        sizeRefp->user1(true);
        nodep->replaceWith(sizeRefp);
        VL_DO_DANGLING(pushDeletep(nodep), nodep);
    }
    void visit(AstNode* nodep) override { iterateChildren(nodep); }

public:
    // CONSTRUCTORS
    explicit StdRandomizeSizeVarVisitor(AstNode* nodep) { iterate(nodep); }
};

//######################################################################
// Collects the arrays whose size() a constraint or an inline 'with' reads

class SolverSizedArrayVisitor final : public VNVisitorConst {
    std::unordered_set<const AstVar*>& m_varps;  // Result
    bool m_inConstraint = false;  // Under a constraint or a 'with' clause

    void visit(AstConstraint* nodep) override {
        VL_RESTORER(m_inConstraint);
        m_inConstraint = true;
        iterateChildrenConst(nodep);
    }
    void visit(AstWith* nodep) override {
        VL_RESTORER(m_inConstraint);
        m_inConstraint = true;
        iterateChildrenConst(nodep);
    }
    void visit(AstCMethodHard* nodep) override {
        const AstNodeVarRef* const refp = VN_CAST(nodep->fromp(), NodeVarRef);
        if (m_inConstraint && refp
            && (nodep->method() == VCMethod::DYN_SIZE
                || nodep->method() == VCMethod::ASSOC_SIZE)) {
            m_varps.emplace(refp->varp());
        }
        iterateChildrenConst(nodep);
    }
    void visit(AstNode* nodep) override { iterateChildrenConst(nodep); }

public:
    SolverSizedArrayVisitor(AstNetlist* nodep, std::unordered_set<const AstVar*>& varps)
        : m_varps{varps} {
        iterateConst(nodep);
    }
};

//######################################################################
// Largest parts of a constraint condition that are computed before the solve and have side
// effects

class ConstraintImpurePartVisitor final : public VNVisitorConst {
    // STATE
    std::vector<AstNodeExpr*> m_partps;  // Parts found

    // VISITORS
    void visit(AstNodeExpr* nodep) override {
        if (nodep->isPure()) return;
        if (!nodep->user1()) {
            m_partps.push_back(nodep);
            return;
        }
        iterateChildrenConst(nodep);
    }
    void visit(AstNode* nodep) override { iterateChildrenConst(nodep); }

public:
    // CONSTRUCTORS
    explicit ConstraintImpurePartVisitor(AstNodeExpr* condp) { iterateConst(condp); }
    const std::vector<AstNodeExpr*>& partps() const { return m_partps; }
};

//######################################################################
// Conditions under which the size references of each array in a constraint apply

class ConstraintSizeGuardVisitor final : public VNVisitorConst {
    // Array -> condition under which one of its size references applies, null if one always does
    using Guards = std::unordered_map<const AstVar*, AstNodeExpr*>;
    // Condition with side effects -> member holding its value
    using Captures = std::vector<std::pair<AstNodeExpr*, AstVar*>>;
    // STATE
    AstClass* const m_classp;  // Class of the constraint
    const std::unordered_map<const AstVar*, AstVar*>& m_arrays;  // Size variable -> its array
    std::unordered_set<const AstVar*>& m_solvedps;  // Arrays whose size relates to solved values
    Captures m_capturedps;  // Conditions the guards read through a member
    Guards m_guardps;  // Of the nodes iterated so far
    std::vector<const AstVar*> m_itemArrays;  // Arrays the constraint expression iterated sizes
    bool m_itemSolved = false;  // That expression reads a solved variable other than a size
    bool m_inLoop = false;  // Under a foreach or a with-clause, whose variables bind only there
    bool m_inForeach = false;  // In the body of a foreach whose element conditions are covered

    // METHODS
    // Add that a size reference of an array applies when a condition holds, always if none
    void addGuard(const AstVar* arrVarp, AstNodeExpr* condp) {
        if (!m_guardps.count(arrVarp)) {
            m_guardps.emplace(arrVarp, condp);
            return;
        }
        AstNodeExpr*& prevp = m_guardps.at(arrVarp);
        if (prevp && condp && !prevp->sameTree(condp)) {
            const bool solved = prevp->user1() || condp->user1();
            prevp = new AstLogOr{condp->fileline(), prevp, condp};
            prevp->user1(solved);
        } else if (prevp && !condp) {
            VL_DO_CLEAR(prevp->deleteTree(), prevp = nullptr);
        } else if (condp) {
            VL_DO_DANGLING(condp->deleteTree(), condp);
        }
    }
    Guards guardsOf(AstNode* nodep) {
        Guards guardps;
        std::swap(guardps, m_guardps);
        iterateAndNextConstNull(nodep);
        std::swap(guardps, m_guardps);
        return guardps;
    }
    // The condition as a guard reads it, or null if it cannot: a part with side effects is
    // computed only where it is written, so the guard reads the member its value is captured in
    AstNodeExpr* newCondp(AstNodeExpr* condp) {
        AstNodeExpr* guardp = condp->cloneTreePure(false);
        if (condp->isPure()) return guardp;
        const ConstraintImpurePartVisitor partVisitor{condp};
        for (AstNodeExpr* const partp : partVisitor.partps()) {
            AstNode* const copyp = partp->clonep();
            AstVar* varp = nullptr;
            for (const std::pair<AstNodeExpr*, AstVar*>& capture : m_capturedps) {
                if (capture.first == partp) varp = capture.second;
            }
            if (!varp) {
                varp = new AstVar{partp->fileline(), VVarType::MEMBER, "__Vsize_cond",
                                  partp->dtypep()};
                m_capturedps.emplace_back(partp, varp);
            }
            AstVarRef* const refp
                = new AstVarRef{partp->fileline(), m_classp, varp, VAccess::READ};
            if (copyp == guardp) {
                guardp = refp;
            } else {
                copyp->replaceWith(refp);
            }
            VL_DO_DANGLING(copyp->deleteTree(), copyp);
        }
        if (guardp->isPure()) return guardp;
        VL_DO_DANGLING(guardp->deleteTree(), guardp);
        return nullptr;
    }
    // Add the guards of a branch taken when a condition holds, or does not if negated
    void addBranch(AstNodeExpr* condp, bool negate, const Guards& branchps) {
        // A foreach body computes a condition with side effects once per element
        const bool usable = !m_inLoop && (!m_inForeach || condp->isPure());
        for (const auto& it : branchps) {
            AstNodeExpr* guardp = usable ? newCondp(condp) : nullptr;
            if (!guardp) {
                addGuard(it.first, it.second);
                continue;
            }
            if (condp->user1()) m_solvedps.insert(it.first);
            FileLine* const fl = condp->fileline();
            if (negate) {
                const bool solved = guardp->user1();
                guardp = new AstLogNot{fl, guardp};
                guardp->user1(solved);
            }
            if (it.second) {
                const bool solved = guardp->user1() || it.second->user1();
                guardp = new AstLogAnd{fl, guardp, it.second};
                guardp->user1(solved);
            }
            addGuard(it.first, guardp);
        }
    }
    void iterateLoop(AstNode* nodep) {
        VL_RESTORER(m_inLoop);
        m_inLoop = true;
        iterateChildrenConst(nodep);
    }

    // VISITORS
    void visit(AstConstraintIf* nodep) override {
        iterateAndNextConstNull(nodep->condp());
        Guards thenps = guardsOf(nodep->thensp());
        Guards elseps = guardsOf(nodep->elsesp());
        for (auto& it : thenps) {
            // A reference applying on both branches always applies
            if (it.second || !elseps.count(it.first) || elseps.at(it.first)) continue;
            addGuard(it.first, nullptr);
            elseps.erase(it.first);
        }
        addBranch(nodep->condp(), false, thenps);
        addBranch(nodep->condp(), true, elseps);
    }
    void visit(AstLogIf* nodep) override {
        iterateAndNextConstNull(nodep->lhsp());
        addBranch(nodep->lhsp(), false, guardsOf(nodep->rhsp()));
    }
    void visit(AstConstraintForeach* nodep) override {
        // A reference in the body of a one-dimensional foreach applies when its conditions hold
        // for an element
        AstVar* const idxVarp = VN_CAST(nodep->headerp()->elementsp(), Var);
        if (m_inLoop || m_inForeach || !idxVarp || idxVarp->nextp()) {
            iterateLoop(nodep);
            return;
        }
        Guards bodyps;
        {
            VL_RESTORER(m_inForeach);
            m_inForeach = true;
            bodyps = guardsOf(nodep->bodyp());
        }
        for (const auto& it : bodyps) {
            if (!it.second) {
                addGuard(it.first, nullptr);
                continue;
            }
            FileLine* const fl = it.second->fileline();
            AstCMethodHard* const anyp
                = new AstCMethodHard{fl, nodep->headerp()->fromp()->cloneTreePure(false),
                                     VCMethod::ARRAY_ANY, it.second};
            anyp->addPinsp(new AstVarRef{fl, idxVarp, VAccess::READ});
            anyp->dtypeSetBit();
            anyp->user1(true);
            addGuard(it.first, anyp);
        }
    }
    void visit(AstWith* nodep) override { iterateLoop(nodep); }
    void visit(AstConstraintExpr* nodep) override {
        VL_RESTORER_CLEAR(m_itemArrays);
        VL_RESTORER(m_itemSolved);
        m_itemSolved = false;
        iterateChildrenConst(nodep);
        if (m_itemSolved) m_solvedps.insert(m_itemArrays.begin(), m_itemArrays.end());
    }
    void visit(AstNodeVarRef* nodep) override {
        const auto it = m_arrays.find(nodep->varp());
        if (it != m_arrays.end()) {
            addGuard(it->second, nullptr);
            m_itemArrays.push_back(it->second);
        } else if (nodep->user1()) {
            m_itemSolved = true;
        }
    }
    void visit(AstNode* nodep) override { iterateChildrenConst(nodep); }

public:
    // CONSTRUCTORS
    ConstraintSizeGuardVisitor(AstClass* classp, AstNode* itemsp, const AstNode* endp,
                               const std::unordered_map<const AstVar*, AstVar*>& arrays,
                               Guards& guardps, std::unordered_set<const AstVar*>& solvedps)
        : m_classp{classp}
        , m_arrays{arrays}
        , m_solvedps{solvedps} {
        for (AstNode* itemp = itemsp; itemp != endp; itemp = itemp->nextp()) iterateConst(itemp);
        std::swap(guardps, m_guardps);
    }
    const Captures& capturedps() const { return m_capturedps; }
};

//######################################################################
// SMT-LIB solver back-end

class SolverSmtLowering final : public V3SolverLowering {
    // STATE
    std::unordered_set<const AstVar*> m_sizedVarps;  // Arrays a size() constrains
    // Non-random variables 'with' terms of the design read as solver variables
    std::unordered_set<const AstVar*> m_withSolvedVars;
    int m_distNum = 0;  // Dist bucket variable counter within a class for var naming
    std::set<std::string> m_writtenVars;  // Track write_var calls per class to avoid duplicates
    std::unordered_map<const AstVar*, uint32_t> m_softVarIds;  // Soft constraint variable ids
    std::map<AstClass*, VInsertionSet<AstVar*>> m_sizeConstrainedArrays;  // Per-class arrays
    // Arrays whose size each constraint references; the constraints outlive this lowering
    std::unordered_map<const AstConstraint*, VInsertionSet<AstVar*>> m_sizeRefArrays;
    // Arrays sized by an always-active class constraint
    std::unordered_set<const AstVar*> m_classSizedArrays;
    // First implicit size >= 0 item appended to each constraint
    std::unordered_map<const AstConstraint*, const AstNode*> m_sizeGteZerops;
    // Per constraint, the guard variable of each array, none if a size reference always applies
    std::unordered_map<const AstConstraint*, std::unordered_map<const AstVar*, AstVar*>>
        m_sizeGuardVarps;
    // Guard variables of conditions on solved variables that call no function
    std::unordered_set<const AstVar*> m_solvedGuardVarps;
    // Statements keeping sizes no reference applies to, run before resizing after the solve
    std::unordered_map<const AstClass*, AstNodeStmt*> m_sizeKeepps;
    // Arrays with a size reference under a condition on solved variables, or relating to them
    std::unordered_set<const AstVar*> m_solvedSizeArrays;
    uint32_t m_uniqueConstraintId = 0;  // current ID of unique call
    std::unordered_map<const AstVar*, AstVar*> m_sizeVarArrays;  // Array of each size variable
    std::unordered_set<const AstNode*> m_sizeDomainps;  // Generated 'size >= 0' constraints
    std::unordered_map<const AstConstraint*, SizeRefs> m_sizeRefs;  // Per constraint

    // METHODS
    AstVar* getStaticRandModeVar(AstClass* const classp) {
        return m_modeVars.staticRandModeVarp(classp);
    }
    AstVar* getStaticConstraintModeVar(AstClass* const classp) {
        return m_modeVars.staticConstraintModeVarp(classp);
    }
    static AstVar* getConstraintModeVar(AstClass* const classp) {
        return RandModeVars::constraintModeVarp(classp);
    }

    // Row or constant slice of a fixed-size array of basic integral elements at indices known
    // before the solve, e.g. 'g[i]' or 'g[1][1:4]' of 'g[3][6]'
    static bool isUniqueRow(const AstNodeExpr* exprp) {
        const AstUnpackArrayDType* const arrayDtp
            = VN_CAST(exprp->dtypep()->skipRefp(), UnpackArrayDType);
        if (!arrayDtp || arrayDtp->elementsConst() < 2) return false;
        const AstBasicDType* const elemDtp
            = VN_CAST(arrayDtp->subDTypep()->skipRefToEnump(), BasicDType);
        if (!elemDtp || !elemDtp->isIntegralOrPacked()) return false;
        if (const AstSliceSel* const slicep = VN_CAST(exprp, SliceSel)) exprp = slicep->fromp();
        while (const AstArraySel* const selp = VN_CAST(exprp, ArraySel)) {
            if (!SolverStateIndexVisitor::isStateIndex(selp->bitp())) return false;
            exprp = selp->fromp();
        }
        // A randc variable shall not be in a uniqueness group (IEEE 1800-2023 18.5.4)
        // A rand_mode gate is hoisted above element selects only for an instance member
        const AstVarRef* const varRefp = VN_CAST(exprp, VarRef);
        if (!varRefp) return false;
        const AstVar* const varp = varRefp->varp();
        const RandomizeMode randMode = {.asUQuad = varp->user1()};
        return !varp->isRandC()
               && (!randMode.usesMode || (varp->isClassMember() && !varp->lifetime().isStatic()));
    }
    // Expand unique{a,b,c} with explicit elements into pairwise != constraints.
    // Whole-array unique{arr} is left for ConstraintExprVisitor's rand_unique handling.
    // Recurses into conditional and foreach bodies, so that the pairwise
    // constraints stay under the guard they were written under.
    static void expandUniqueElementList(AstNode* itemsp) {
        for (AstNode* const itemp : VNList<AstNode>{itemsp}) {
            if (const AstConstraintIf* const ifp = VN_CAST(itemp, ConstraintIf)) {
                expandUniqueElementList(ifp->thensp());
                expandUniqueElementList(ifp->elsesp());
                continue;
            }
            if (const AstConstraintForeach* const foreachp = VN_CAST(itemp, ConstraintForeach)) {
                expandUniqueElementList(foreachp->bodyp());
                continue;
            }
            AstConstraintUnique* const uniquep = VN_CAST(itemp, ConstraintUnique);
            if (!uniquep) continue;

            std::vector<AstNodeExpr*> exprItems;
            bool hasArrayVarRef = false;
            for (AstNodeExpr* const rp : uniquep->rangespList()) {
                if (const AstVarRef* const vrp = VN_CAST(rp, VarRef)) {
                    // A container's elements are made distinct by rand_unique, not pairwise
                    const AstNodeDType* const dtypep = vrp->varp()->dtypep()->skipRefp();
                    if (VN_IS(dtypep, NodeArrayDType) || VN_IS(dtypep, QueueDType)
                        || VN_IS(dtypep, DynArrayDType) || VN_IS(dtypep, AssocArrayDType)
                        || VN_IS(dtypep, WildcardArrayDType)) {
                        hasArrayVarRef = true;
                        continue;
                    }
                }
                exprItems.push_back(rp);
            }

            if (exprItems.size() >= 2) {
                FileLine* const fl = uniquep->fileline();
                for (size_t i = 0; i < exprItems.size(); i++) {
                    for (size_t j = i + 1; j < exprItems.size(); j++) {
                        AstNodeExpr* const lhsp = exprItems[i]->cloneTree(false);
                        AstNodeExpr* const rhsp = exprItems[j]->cloneTree(false);
                        AstNeq* const neqp = new AstNeq{fl, lhsp, rhsp};
                        neqp->user1(true);
                        AstConstraintExpr* const cexprp = new AstConstraintExpr{fl, neqp};
                        uniquep->addNextHere(cexprp);
                    }
                }
                if (!hasArrayVarRef) {
                    uniquep->unlinkFrBack();
                    VL_DO_DANGLING(uniquep->deleteTree(), uniquep);
                }
            } else if (exprItems.size() == 1 && !hasArrayVarRef && !isUniqueRow(exprItems[0])) {
                // A set of one element is unique whatever that element holds
                uniquep->unlinkFrBack();
                VL_DO_DANGLING(uniquep->deleteTree(), uniquep);
            }
        }
    }
    void createRandomGenerator(AstClass* const classp) {
        if (classp->user3p()) return;
        if (AstClass* const superp = m_modeVars.stateBasep(classp)) {
            createRandomGenerator(superp);
            return;
        }
        AstVar* const genp = new AstVar{classp->fileline(), VVarType::MEMBER, "constraint",
                                        classp->findBasicDType(VBasicDTypeKwd::RANDOM_GENERATOR)};
        genp->user2p(classp);
        classp->addMembersp(genp);
        classp->user3p(genp);
    }
    AstTask* createPrepareConstrainedArraysTask(AstClass* const classp) {
        static const char* const name = "__Vprepare_constrained_arrays";
        AstTask* const taskp = new AstTask{classp->fileline(), name};
        taskp->classMethod(true);
        classp->addMembersp(taskp);
        m_memberMap.insert(classp, taskp);
        return taskp;
    }
    AstTask* getCreateAggrResizeTask(AstClass* const classp) {
        static constexpr const char* const name = "__Vresize_constrained_arrays";
        AstTask* resizeTaskp = VN_AS(m_memberMap.findMember(classp, name), Task);
        if (resizeTaskp) return resizeTaskp;
        resizeTaskp = new AstTask{classp->fileline(), name};
        resizeTaskp->classMethod(true);
        resizeTaskp->isVirtual(true);
        classp->addMembersp(resizeTaskp);
        m_memberMap.insert(classp, resizeTaskp);
        return resizeTaskp;
    }
    static void addSetRandMode(AstNodeFTask* const ftaskp, AstVar* const genp,
                               AstVar* const randModeVarp) {
        FileLine* const fl = ftaskp->fileline();
        AstCMethodHard* const setRandModep = new AstCMethodHard{
            fl, new AstVarRef{fl, VN_AS(genp->user2p(), NodeModule), genp, VAccess::WRITE},
            VCMethod::CLASS_SET_RANDMODE,
            new AstVarRef{fl, VN_AS(randModeVarp->user2p(), NodeModule), randModeVarp,
                          VAccess::READ}};
        setRandModep->dtypeSetVoid();
        ftaskp->addStmtsp(setRandModep->makeStmt());
    }
    static void addSetStaticRandMode(AstNodeFTask* const ftaskp, AstVar* const genp,
                                     AstVar* const staticRandModeVarp) {
        FileLine* const fl = ftaskp->fileline();
        AstCMethodHard* const setp = new AstCMethodHard{
            fl, new AstVarRef{fl, VN_AS(genp->user2p(), NodeModule), genp, VAccess::WRITE},
            VCMethod::RANDOMIZER_SET_STATIC_RANDMODE,
            new AstVarRef{fl, VN_AS(staticRandModeVarp->user2p(), NodeModule), staticRandModeVarp,
                          VAccess::READ}};
        setp->dtypeSetVoid();
        ftaskp->addStmtsp(setp->makeStmt());
    }
    AstNodeStmt* wrapIfConstraintMode(AstClass* classp, AstConstraint* const constrp,
                                      AstNodeStmt* stmtp) {
        const RandomizeMode rmode = {.asUQuad = constrp->user1()};
        if (!rmode.usesMode) return stmtp;
        if (const ConstraintCopyPath* const pathp = m_modeVars.constraintCopyPathp(constrp)) {
            // A copy of a member object's constraint has the mode of that object
            FileLine* const fl = stmtp->fileline();
            const std::vector<AstVar*>& members = pathp->second;
            AstNodeExpr* objp = new AstVarRef{fl, pathp->first, members.front(), VAccess::READ};
            for (size_t i = 1; i < members.size(); ++i) {
                objp = new AstMemberRef{fl, objp, members[i]};
            }
            AstClass* const objClassp
                = VN_AS(members.back()->dtypep()->skipRefp(), ClassRefDType)->classp();
            AstDynArraySel* const atp = new AstDynArraySel{
                fl, new AstMemberRef{fl, objp, getConstraintModeVar(objClassp)},
                new AstConst{fl, rmode.index}};
            atp->dtypeSetUInt32();
            return new AstIf{fl, atp, stmtp};
        }
        // A static constraint has the mode of its class, also in a holder solving a copy of it
        AstVar* const modeVarp = constrp->isStatic()
                                     ? getStaticConstraintModeVar(VN_AS(constrp->user4p(), Class))
                                     : getConstraintModeVar(classp);
        return RandModeVars::wrapIfMode(rmode, modeVarp, stmtp);
    }
    AstNodeExpr* newConstraintModeRead(AstClass* classp, const AstConstraint* const constrp) {
        FileLine* const fl = constrp->fileline();
        const RandomizeMode rmode = {.asUQuad = constrp->user1()};
        if (!rmode.usesMode) return new AstConst{fl, AstConst::BitTrue{}};
        AstVar* const modeVarp = constrp->isStatic() ? getStaticConstraintModeVar(classp)
                                                     : getConstraintModeVar(classp);
        AstDynArraySel* const atp = new AstDynArraySel{
            fl, new AstVarRef{fl, VN_AS(modeVarp->user2p(), NodeModule), modeVarp, VAccess::READ},
            new AstConst{fl, rmode.index}};
        atp->dtypeSetUInt32();
        return atp;
    }
    AstTask* newSetupConstraintTask(AstClass* const nodep, const std::string& name) {
        AstTask* const taskp = new AstTask{nodep->fileline(), name + "_setup_constraint"};
        taskp->classMethod(true);
        nodep->addMembersp(taskp);
        return taskp;
    }
    AstTask* newResizeConstrainedArrayTask(AstClass* const nodep, const std::string& name) {
        AstTask* const taskp = new AstTask{nodep->fileline(), name + "_resize_constrained_array"};
        taskp->classMethod(true);
        nodep->addMembersp(taskp);
        return taskp;
    }
    AstNodeStmt* implementConstraintsClear(FileLine* const fileline, AstVar* const genp) {
        AstCMethodHard* const clearp = new AstCMethodHard{
            fileline,
            new AstVarRef{fileline, VN_AS(genp->user2p(), NodeModule), genp, VAccess::READWRITE},
            VCMethod::RANDOMIZER_CLEARCONSTRAINTS};
        clearp->dtypeSetVoid();
        return clearp->makeStmt();
    }
    AstNodeStmt* implementConstraintsClearAll(FileLine* const fileline, AstVar* const genp) {
        AstCMethodHard* const clearp = new AstCMethodHard{
            fileline,
            new AstVarRef{fileline, VN_AS(genp->user2p(), NodeModule), genp, VAccess::READWRITE},
            VCMethod::RANDOMIZER_CLEARALL};
        clearp->dtypeSetVoid();
        return clearp->makeStmt();
    }
    // Get or create a size variable for a constrained dynamic/queue/assoc array.
    // Returns the size variable. Sets wasCreated=true if a new variable was made.
    AstVar* createOrGetSizeVar(AstClass* const classp, AstVar* const arrVarp, FileLine* const fl,
                               AstNodeDType* const signed32DTypep, bool& wasCreated) {
        AstVar* sizeVarp = VN_CAST(arrVarp->user4p(), Var);
        wasCreated = false;
        if (!sizeVarp) {
            sizeVarp
                = new AstVar{fl, VVarType::MEMBER, SmtUtil::sizeVarName(arrVarp), signed32DTypep};
            classp->addMembersp(sizeVarp);
            m_memberMap.insert(classp, sizeVarp);
            sizeVarp->user2p(classp);
            arrVarp->user4p(sizeVarp);
            m_sizeVarArrays.emplace(sizeVarp, arrVarp);
            wasCreated = true;
        }
        return sizeVarp;
    }
    // Build a size >= 0 constraint expression (signed int size must be non-negative).
    // Returns a new AstConstraintExpr with user1 bits set for solver visibility.
    AstConstraintExpr* createSizeGteZeroConstraint(FileLine* const fl, AstVar* const sizeVarp,
                                                   AstNodeExpr* derefFromp = nullptr) {
        AstNodeExpr* sizeNodeExprp = nullptr;
        if (derefFromp) {
            sizeNodeExprp = buildMemberRefExprp(derefFromp, sizeVarp);
        } else {
            sizeNodeExprp = new AstVarRef{fl, sizeVarp, VAccess::READ};
        }
        sizeNodeExprp->user1(true);
        AstGteS* const sizeGtep = new AstGteS{fl, sizeNodeExprp, new AstConst{fl, 0}};
        sizeGtep->user1(true);
        AstConstraintExpr* const exprp = new AstConstraintExpr{fl, sizeGtep};
        m_sizeDomainps.insert(exprp);
        return exprp;
    }
    // Constraint limiting a bounded queue's size (IEEE 1800-2023 7.10.5); nullptr when unbounded
    AstConstraintExpr* newQueueBoundConstraintp(FileLine* const fl, const AstVar* const arrVarp,
                                                AstVar* const sizeVarp,
                                                AstNodeExpr* derefFromp = nullptr) {
        const AstQueueDType* const queueDtp = VN_CAST(arrVarp->dtypep()->skipRefp(), QueueDType);
        if (!queueDtp || !queueDtp->boundp()) return nullptr;
        AstNodeExpr* boundp = V3Const::constifyEdit(queueDtp->boundp()->cloneTree(false));
        const int bound = VN_AS(boundp, Const)->toSInt();
        VL_DO_DANGLING(boundp->deleteTree(), boundp);
        if (bound < 0) return nullptr;
        AstNodeExpr* const sizep = derefFromp ? buildMemberRefExprp(derefFromp, sizeVarp)
                                              : new AstVarRef{fl, sizeVarp, VAccess::READ};
        sizep->user1(true);
        AstLteS* const sizeLtep
            = new AstLteS{fl, sizep, new AstConst{fl, static_cast<uint32_t>(bound + 1)}};
        sizeLtep->user1(true);
        return new AstConstraintExpr{fl, sizeLtep};
    }
    // Returns MemberRef chain, with deepest VarRef being reference to deepestVarp
    AstNodeExpr* buildMemberRefExprp(AstNodeExpr* exprp, AstVar* deepestVarp) {
        UASSERT_OBJ(VN_IS(exprp, MemberRef) || VN_IS(exprp, VarRef), exprp,
                    "Should be MemberRef or VarRef");

        AstNodeExpr* resExprp = nullptr;
        if (const AstMemberRef* const memberRefp = VN_CAST(exprp, MemberRef)) {
            resExprp = buildMemberRefExprp(memberRefp->fromp(), nullptr);
            AstVar* varp = memberRefp->varp();
            if (deepestVarp) varp = deepestVarp;
            resExprp = new AstMemberRef{exprp->fileline(), resExprp, varp};
        } else if (const AstVarRef* const varRefp = VN_CAST(exprp, VarRef)) {
            AstVar* varp = varRefp->varp();
            if (deepestVarp) varp = deepestVarp;
            resExprp = new AstVarRef{exprp->fileline(), VN_AS(varp->user2p(), NodeModule), varp,
                                     VAccess::READWRITE};
        }

        resExprp->user1(true);
        return resExprp;
    }

    static void addUpdateRandVarsStmts(AstFunc* const updatep, AstNode* const stmtsp) {
        for (AstNode* const stmtp : VNList<AstNode>{stmtsp}) {
            if (AstBegin* const blockp = VN_CAST(stmtp, Begin)) {
                addUpdateRandVarsStmts(updatep, blockp->stmtsp());
                continue;
            }
            AstStmtExpr* const stmtExprp = VN_CAST(stmtp, StmtExpr);
            if (!stmtExprp) continue;
            AstCMethodHard* const methodp = VN_CAST(stmtExprp->exprp(), CMethodHard);
            if (!methodp || methodp->method() != VCMethod::RANDOMIZER_WRITE_VAR) continue;

            AstNodeVarRef* const varRefp = VN_AS(methodp->pinsp(), NodeVarRef);
            if (varRefp->varp()->lifetime().isStatic()) {
                // There is no need to update pointer to a static variable
                continue;
            }
            AstCMethodHard* const updateMethodp = new AstCMethodHard{
                methodp->fileline(), methodp->fromp()->cloneTreePure(false),
                VCMethod::RANDOMIZER_UPDATE_VAR, varRefp->cloneTreePure(false)};
            updateMethodp->dtypeSetVoid();
            AstNodeExpr* const namep = VN_AS(varRefp->nextp()->nextp(), NodeExpr);
            updateMethodp->addPinsp(namep->cloneTreePure(false));
            updateMethodp->method(VCMethod::RANDOMIZER_UPDATE_VAR);
            updatep->addStmtsp(updateMethodp->makeStmt());
        }
    }

    void addUpdateRandVarsBody(AstClass* const nodep, AstFunc* const randomizep) {
        UASSERT_OBJ(!nodep->hasRandVarsUpdate(), nodep, "__VupdateRandVars already exists");
        AstFunc* const updatep = new AstFunc{nodep->fileline(), "__VupdateRandVars"};
        updatep->classMethod(true);
        updatep->isVirtual(true);
        updatep->keepAlive(true);
        updatep->needsSyms(false);
        nodep->addMembersp(updatep);
        nodep->hasRandVarsUpdate(true);

        for (AstClass* classp = nodep; classp;
             classp = classp->extendsp() ? classp->extendsp()->classp() : nullptr) {
            AstNodeFTask* const newp = VN_AS(m_memberMap.findMember(classp, "new"), NodeFTask);
            addUpdateRandVarsStmts(updatep, newp->stmtsp());
        }
    }

    // Rewrite a LogIf-of-Dist chain into nested AstConstraintIf. The outermost
    // AstLogIf shell is left for the caller's AstConstraintExpr to free; inner
    // shells are deleted here once their children are transplanted.
    AstConstraintIf* liftLogIfChainToConstraintIf(AstLogIf* logIfp) {
        FileLine* const fl = logIfp->fileline();
        AstNodeExpr* const condp = logIfp->lhsp()->unlinkFrBack();
        AstNodeExpr* const rhsp = logIfp->rhsp()->unlinkFrBack();
        AstNodeConstraintItem* thenBodyp;
        if (AstLogIf* const innerLogIfp = VN_CAST(rhsp, LogIf)) {
            thenBodyp = liftLogIfChainToConstraintIf(innerLogIfp);
            VL_DO_DANGLING(pushDeletep(innerLogIfp), innerLogIfp);
        } else {
            thenBodyp = new AstConstraintExpr{fl, rhsp};
        }
        return new AstConstraintIf{fl, condp, thenBodyp, nullptr};
    }

    static bool distBoundRefsRandVar(const AstNode* boundp) {
        return boundp->exists(
            [](const AstVarRef* vrefp) { return vrefp->varp()->rand().isRandomizable(); });
    }

    static bool distBoundRefsModeVar(const AstNode* boundp) {
        return boundp->exists([](const AstVarRef* vrefp) {
            if (!vrefp->varp()->rand().isRandomizable()) return false;
            const RandomizeMode rmode = {.asUQuad = vrefp->varp()->user1()};
            return rmode.usesMode;
        });
    }

    // (distExpr >= lo) && (distExpr <= hi); signed comparisons for signed vars
    static AstNodeExpr* newDistRangeMembership(AstDist* distp, const AstInsideRange* irp) {
        FileLine* const fl = distp->fileline();
        const bool isSigned = distp->exprp()->isSigned();
        AstNodeExpr* const distExprGtep = distp->exprp()->cloneTreePure(false);
        AstNodeExpr* const distExprLtep = distp->exprp()->cloneTreePure(false);
        AstNodeExpr* const gep
            = isSigned ? static_cast<AstNodeExpr*>(
                             new AstGteS{fl, distExprGtep, irp->lhsp()->cloneTreePure(false)})
                       : static_cast<AstNodeExpr*>(
                             new AstGte{fl, distExprGtep, irp->lhsp()->cloneTreePure(false)});
        AstNodeExpr* const lep
            = isSigned ? static_cast<AstNodeExpr*>(
                             new AstLteS{fl, distExprLtep, irp->rhsp()->cloneTreePure(false)})
                       : static_cast<AstNodeExpr*>(
                             new AstLte{fl, distExprLtep, irp->rhsp()->cloneTreePure(false)});
        // Each new node depends on a random variable as its operands do
        gep->user1(distExprGtep->user1() || irp->lhsp()->user1());
        lep->user1(distExprLtep->user1() || irp->rhsp()->user1());
        AstNodeExpr* const andp = new AstLogAnd{fl, gep, lep};
        andp->user1(gep->user1() || lep->user1());
        return andp;
    }

    // Sign-extend signed bounds up to 64 bits, so a range crossing zero gets its true size
    static uint64_t distBoundQuad(const AstConst* constp) {
        if (constp->isSigned() && constp->width() <= 64) return constp->num().toSQuad();
        return constp->toUQuad();
    }
    static AstNodeExpr* newDistBound64(FileLine* fl, AstNodeExpr* boundp) {
        AstNodeExpr* const exprp = boundp->cloneTreePure(false);
        if (exprp->isSigned() && exprp->width() <= 64) return new AstExtendS{fl, exprp, 64};
        return new AstExtend{fl, exprp, 64};
    }

    // A range wider than 64 bits whose size or uniform pick needs a bound that reads a variable
    // other than a parameter, or a constant above 64 bits
    static bool distRangeTooWide(const AstDist* distp) {
        for (const AstDistItem* const ditemp : distp->itemspList()) {
            const AstInsideRange* const irp = VN_CAST(ditemp->rangep(), InsideRange);
            if (!irp || irp->lhsp()->width() <= 64) continue;
            const bool solved
                = distBoundRefsRandVar(irp->lhsp()) || distBoundRefsRandVar(irp->rhsp());
            if (ditemp->isWhole() && solved) continue;
            for (const AstNodeExpr* const boundp : {irp->lhsp(), irp->rhsp()}) {
                if (const AstConst* const constp = VN_CAST(boundp, Const)) {
                    if (constp->num().mostSetBitP1() > 64) return true;
                } else if (boundp->exists([](const AstNodeVarRef* refp) {
                               return !refp->varp()->isParam();
                           })) {
                    return true;
                }
            }
        }
        return false;
    }

    // Location for a generated compare of range bounds, which a constant bound can make constant
    static FileLine* newBoundCompareFl(FileLine* fl) {
        FileLine* const cmpFlp = new FileLine{fl};
        cmpFlp->modifyWarnOff(V3ErrorCode::UNSIGNED, true);
        cmpFlp->modifyWarnOff(V3ErrorCode::CMPCONST, true);
        return cmpFlp;
    }

    // Weight scale of a range (nullptr for 1): its number of values for ':=', 1 for ':/', and 0
    // when empty (IEEE 1800-2023 11.4.13) unless a bound is solved together with the dist
    static AstNodeExpr* newDistRangeScale(FileLine* fl, const AstInsideRange* irp, bool whole) {
        const bool narrow = irp->lhsp()->width() <= 64;
        const AstConst* const lop = VN_CAST(irp->lhsp(), Const);
        const AstConst* const hip = VN_CAST(irp->rhsp(), Const);
        if (lop && hip) {
            const uint64_t lo = distBoundQuad(lop);
            const uint64_t hi = distBoundQuad(hip);
            const bool empty
                = lop->isSigned() ? static_cast<int64_t>(hi) < static_cast<int64_t>(lo) : hi < lo;
            if (narrow && empty) return new AstConst{fl, AstConst::Unsized64{}, 0};
            if (whole) return nullptr;
            return new AstConst{fl, AstConst::Unsized64{}, hi - lo + 1};
        }
        const bool checkEmpty
            = narrow && !distBoundRefsRandVar(irp->lhsp()) && !distBoundRefsRandVar(irp->rhsp());
        if (whole && !checkEmpty) return nullptr;
        AstNodeExpr* const lo64p = newDistBound64(fl, irp->lhsp());
        AstNodeExpr* const hi64p = newDistBound64(fl, irp->rhsp());
        if (!checkEmpty) {
            return new AstAdd{fl, new AstConst{fl, AstConst::Unsized64{}, 1},
                              new AstSub{fl, hi64p, lo64p}};
        }
        AstNodeExpr* const countp
            = whole ? static_cast<AstNodeExpr*>(new AstConst{fl, AstConst::Unsized64{}, 1})
                    : new AstAdd{fl, new AstConst{fl, AstConst::Unsized64{}, 1},
                                 new AstSub{fl, hi64p->cloneTreePure(false),
                                            lo64p->cloneTreePure(false)}};
        FileLine* const cmpFlp = newBoundCompareFl(fl);
        AstNodeExpr* const emptyp
            = irp->lhsp()->isSigned() ? static_cast<AstNodeExpr*>(new AstGtS{cmpFlp, lo64p, hi64p})
                                      : static_cast<AstNodeExpr*>(new AstGt{cmpFlp, lo64p, hi64p});
        return new AstCond{fl, emptyp, new AstConst{fl, AstConst::Unsized64{}, 0}, countp};
    }

    struct DistBucket final {
        AstNodeExpr* rangep;  // A single value or an InsideRange
        AstNodeExpr* weightExprp;  // Effective 64-bit weight (range weight scaled by size)
        bool literalWeight;  // Weight is a constant, known to be nonzero
        AstNodeExpr* pickp;  // Uniform pick of an unlisted value, only for 'default'
    };

    // A random 64-bit value for a dist; one with a 'default' item draws from the object's
    // generator (IEEE 1800-2023 18.13)
    static AstNodeExpr* newDistRand64(AstDist* distp) {
        FileLine* const fl = distp->fileline();
        for (const AstDistItem* const itemp : distp->itemspList()) {
            if (!itemp->rangep()) return new AstRandRNG{fl, distp->findUInt64DType()};
        }
        AstNodeExpr* const randp = new AstRand{fl, nullptr, false};
        randp->dtypeSetUInt64();
        return randp;
    }

    // Uniform pick of one value no item lists, nullptr when every value is listed. The values
    // are those of the expression's type before widening.
    AstNodeExpr* newDistDefaultPick(AstDist* distp) {
        FileLine* const fl = distp->fileline();
        const int width = distp->exprp()->width();
        std::vector<uint64_t> listed;
        for (const AstDistItem* const ditemp : distp->itemspList()) {
            if (!ditemp->rangep()) continue;
            AstNodeExpr* const foldedp
                = V3Const::constifyEdit(ditemp->rangep()->cloneTreePure(false));
            listed.push_back(VN_AS(foldedp, Const)->toUQuad() & VL_MASK_Q(width));
            VL_DO_DANGLING(foldedp->deleteTree(), foldedp);
        }
        std::sort(listed.begin(), listed.end());
        const AstNodeExpr* basep = distp->exprp();
        if (const AstExtend* const extp = VN_CAST(basep, Extend)) basep = extp->lhsp();
        const uint64_t maxValue = VL_MASK_Q(basep->width());
        std::vector<std::pair<uint64_t, uint64_t>> gaps;
        uint64_t next = 0;
        bool covered = false;
        for (const uint64_t value : listed) {
            if (value < next) continue;
            if (value > maxValue) break;
            if (value > next) gaps.emplace_back(next, value - 1);
            if (value == maxValue) {
                covered = true;
                break;
            }
            next = value + 1;
        }
        if (!covered) gaps.emplace_back(next, maxValue);
        const auto newRandp = [&]() { return newDistRand64(distp); };
        AstNodeExpr* pickp = nullptr;
        uint64_t total = 0;  // Values in this gap and the later ones
        for (auto it = gaps.rbegin(); it != gaps.rend(); ++it) {
            const uint64_t size = it->second - it->first + 1;  // Zero for all 2^64 values
            total += size;
            AstNodeExpr* offsetp = newRandp();
            if (size) {
                offsetp
                    = new AstModDiv{fl, offsetp, new AstConst{fl, AstConst::Unsized64{}, size}};
            }
            V3Number lo{fl, width, 0};
            lo.setQuad(it->first);
            AstNodeExpr* const exprp = distp->exprp()->cloneTreePure(false);
            exprp->user1(true);
            AstNodeExpr* const eqp = new AstEq{
                fl, exprp, new AstAdd{fl, new AstConst{fl, lo}, new AstCCast{fl, offsetp, width}}};
            eqp->user1(true);
            if (!pickp) {
                pickp = eqp;
                continue;
            }
            // This gap with probability size/total, else one of the later gaps
            AstNodeExpr* const condp = new AstLt{
                fl, new AstModDiv{fl, newRandp(), new AstConst{fl, AstConst::Unsized64{}, total}},
                new AstConst{fl, AstConst::Unsized64{}, size}};
            condp->user1(true);
            pickp = new AstCond{fl, condp, eqp, pickp};
            pickp->user1(true);
        }
        return pickp;
    }

    // Non-zero-weight buckets with each weight extended to 64 bits.
    std::vector<DistBucket> collectDistBuckets(AstDist* const distp) {
        FileLine* const fl = distp->fileline();
        std::vector<DistBucket> buckets;
        DistBucket defaultBucket{nullptr, nullptr, false, nullptr};
        for (AstDistItem* const ditemp : distp->itemspList()) {
            if (const AstConst* const constp = VN_CAST(ditemp->weightp(), Const)) {
                if (constp->toUQuad() == 0) continue;
            }
            AstNodeExpr* weightExprp
                = new AstExtend{fl, ditemp->weightp()->cloneTreePure(false), 64};
            if (!ditemp->rangep()) {
                // Last; dropped when no value is left
                defaultBucket.pickp = newDistDefaultPick(distp);
                if (defaultBucket.pickp) {
                    defaultBucket.weightExprp = weightExprp;
                    defaultBucket.literalWeight = VN_IS(ditemp->weightp(), Const);
                } else {
                    VL_DO_DANGLING(weightExprp->deleteTree(), weightExprp);
                }
                continue;
            }
            if (const AstInsideRange* const irp = VN_CAST(ditemp->rangep(), InsideRange)) {
                if (AstNodeExpr* const scalep = newDistRangeScale(fl, irp, ditemp->isWhole())) {
                    weightExprp = new AstMul{fl, weightExprp, scalep};
                }
            }
            buckets.push_back(
                {ditemp->rangep(), weightExprp, VN_IS(ditemp->weightp(), Const), nullptr});
        }
        if (defaultBucket.pickp) buckets.push_back(defaultBucket);
        return buckets;
    }

    // Membership test for one bucket: a range comparison or an equality.
    static AstNodeExpr* newDistMembershipTerm(AstDist* distp, AstNodeExpr* rangep) {
        if (const AstInsideRange* const irp = VN_CAST(rangep, InsideRange)) {
            return newDistRangeMembership(distp, irp);
        }
        FileLine* const fl = distp->fileline();
        if (!rangep) {
            // 'default' holds every value no other item lists, zero-weight items included
            AstNodeExpr* listedp = new AstConst{fl, AstConst::BitFalse{}};
            for (const AstDistItem* const ditemp : distp->itemspList()) {
                if (!ditemp->rangep()) continue;
                listedp
                    = new AstLogOr{fl, listedp, newDistMembershipTerm(distp, ditemp->rangep())};
                listedp->user1(true);
            }
            AstNodeExpr* const notp = new AstLogNot{fl, listedp};
            notp->user1(true);
            return notp;
        }
        AstNodeExpr* const eqExprp = distp->exprp()->cloneTreePure(false);
        AstNodeExpr* const eqp = new AstEq{fl, eqExprp, rangep->cloneTreePure(false)};
        eqp->user1(eqExprp->user1() || rangep->user1());
        return eqp;
    }

    // Hard constraint that the dist value stays inside the union of its ranges
    // (IEEE 1800-2023 18.5.3: values outside the set must never appear).
    AstConstraintExpr* buildDistMembership(AstDist* distp,
                                           const std::vector<DistBucket>& buckets) {
        FileLine* const fl = distp->fileline();
        AstNodeExpr* unionExprp = nullptr;
        for (const auto& bucket : buckets) {
            AstNodeExpr* const memberp = newDistMembershipTerm(distp, bucket.rangep);
            if (!unionExprp) {
                unionExprp = memberp;
            } else {
                unionExprp = new AstLogOr{fl, memberp, unionExprp};
                unionExprp->user1(true);
            }
        }
        AstConstraintExpr* const exprp = new AstConstraintExpr{fl, unionExprp};
        exprp->user4(true);
        return exprp;
    }

    // Gate junction with constants folded and identical terms merged.
    AstNodeExpr* newGateJoin(FileLine* fl, AstNodeExpr* ap, AstNodeExpr* bp, bool isAnd) {
        if (ap->sameTree(bp)) {
            VL_DO_DANGLING(pushDeletep(bp), bp);
            return ap;
        }
        if (VN_IS(bp, Const)) std::swap(ap, bp);
        if (VN_IS(ap, Const)) {
            const bool constWins = VN_AS(ap, Const)->isZero() == isAnd;
            if (!constWins) std::swap(ap, bp);
            VL_DO_DANGLING(pushDeletep(bp), bp);
            return ap;
        }
        if (isAnd) return new AstLogAnd{fl, ap, bp};
        return new AstLogOr{fl, ap, bp};
    }
    AstNodeExpr* newGateOr(FileLine* fl, AstNodeExpr* ap, AstNodeExpr* bp) {
        return newGateJoin(fl, ap, bp, false);
    }
    AstNodeExpr* newGateAnd(FileLine* fl, AstNodeExpr* ap, AstNodeExpr* bp) {
        return newGateJoin(fl, ap, bp, true);
    }

    // The rand_mode bit of varp: static class var, owner object's array via the
    // member select, or this object's array.
    AstNodeExpr* newModeBitRead(AstVar* varp, const AstMemberRef* memberRefp, AstVar* randModeVarp,
                                FileLine* fl) {
        AstNodeExpr* arrayp = nullptr;
        if (varp->lifetime().isStatic()) {
            AstClass* const ownerp = VN_CAST(varp->user2p(), Class);
            UASSERT_OBJ(ownerp, varp, "usesMode static var without an owning class");
            AstVar* const smodep = getStaticRandModeVar(ownerp);
            UASSERT_OBJ(smodep, varp, "usesMode static var without a static rand-mode array");
            arrayp = new AstVarRef{fl, VN_AS(smodep->user2p(), NodeModule), smodep, VAccess::READ};
        } else if (memberRefp) {
            AstVar* const memberModep
                = RandModeVars::randModeVarp(VN_AS(varp->user2p(), NodeModule));
            UASSERT_OBJ(memberModep, varp, "usesMode member without a class rand-mode array");
            arrayp = new AstMemberRef{fl, memberRefp->fromp()->cloneTreePure(false), memberModep};
        } else {
            UASSERT_OBJ(randModeVarp, varp, "rand_mode variable without a class mode array");
            arrayp = new AstVarRef{fl, VN_AS(randModeVarp->user2p(), NodeModule), randModeVarp,
                                   VAccess::READ};
        }
        const RandomizeMode rmode = {.asUQuad = varp->user1()};
        AstDynArraySel* const atp = new AstDynArraySel{fl, arrayp, new AstConst{fl, rmode.index}};
        atp->dtypeSetUInt32();
        return atp;
    }

    // The rand_mode bit of one variable access, or a constant when it has none.
    // A non-rand value can never be re-drawn; a non-rand owner level is skipped.
    AstNodeExpr* newVarGate(AstVar* varp, const AstMemberRef* memberRefp, bool ownerLevel,
                            AstVar* randModeVarp, FileLine* fl) {
        if (!varp->rand().isRandomizable()) {
            return new AstConst{fl, AstConst::BitTrue{}, ownerLevel};
        }
        const RandomizeMode rmode = {.asUQuad = varp->user1()};
        if (!rmode.usesMode) return new AstConst{fl, AstConst::BitTrue{}};
        return newModeBitRead(varp, memberRefp, randModeVarp, fl);
    }

    // Change bit of one variable access, ANDed level by level down the
    // member-select owner path.
    AstNodeExpr* newAccessGate(const AstNode* nodep, bool ownerLevel, AstVar* randModeVarp,
                               FileLine* fl) {
        if (const AstMemberRef* const memberRefp = VN_CAST(nodep, MemberRef)) {
            return newGateAnd(
                fl, newVarGate(memberRefp->varp(), memberRefp, ownerLevel, randModeVarp, fl),
                newAccessGate(memberRefp->fromp(), true, randModeVarp, fl));
        }
        if (const AstNodeVarRef* const refp = VN_CAST(nodep, NodeVarRef)) {
            return newVarGate(refp->varp(), nullptr, ownerLevel, randModeVarp, fl);
        }
        if (const AstNodeSel* const selp = VN_CAST(nodep, NodeSel)) {
            return newAccessGate(selp->fromp(), true, randModeVarp, fl);
        }
        if (distBoundRefsModeVar(nodep)) {
            nodep->v3warn(E_UNSUPPORTED,
                          "Unsupported: 'rand_mode' on a variable used inside this form of"
                          " 'dist' expression");
        }
        return new AstConst{fl, AstConst::BitTrue{}};
    }

    // Gate of one dist expression node: nonzero while its value can still be
    // freshly drawn. Constant when no runtime rand_mode bit is involved.
    AstNodeExpr* newDistGate(const AstNode* nodep, AstVar* randModeVarp, FileLine* fl) {
        if (VN_IS(nodep, NodeVarRef) || VN_IS(nodep, MemberRef)) {
            return newAccessGate(nodep, false, randModeVarp, fl);
        }
        // A selection is drawn through its base; the index never gates.
        if (const AstNodeSel* const selp = VN_CAST(nodep, NodeSel)) {
            return newDistGate(selp->fromp(), randModeVarp, fl);
        }
        if (const AstSel* const selp = VN_CAST(nodep, Sel)) {
            return newDistGate(selp->fromp(), randModeVarp, fl);
        }
        if (const AstStructSel* const selp = VN_CAST(nodep, StructSel)) {
            return newDistGate(selp->fromp(), randModeVarp, fl);
        }
        // A conditional re-draws through an active selector or the selected arm.
        if (const AstCond* const condp = VN_CAST(nodep, Cond)) {
            AstNodeExpr* const thenGatep = newDistGate(condp->thenp(), randModeVarp, fl);
            AstNodeExpr* const elseGatep = newDistGate(condp->elsep(), randModeVarp, fl);
            AstNodeExpr* armGatep = thenGatep;
            if (thenGatep->sameTree(elseGatep)) {
                VL_DO_DANGLING(pushDeletep(elseGatep), elseGatep);
            } else {
                armGatep
                    = new AstCond{fl, condp->condp()->cloneTreePure(false), thenGatep, elseGatep};
            }
            return newGateOr(fl, newDistGate(condp->condp(), randModeVarp, fl), armGatep);
        }
        if (const AstNodeUniop* const uopp = VN_CAST(nodep, NodeUniop)) {
            return newDistGate(uopp->lhsp(), randModeVarp, fl);
        }
        if (const AstNodeBiop* const bopp = VN_CAST(nodep, NodeBiop)) {
            return newGateOr(fl, newDistGate(bopp->lhsp(), randModeVarp, fl),
                             newDistGate(bopp->rhsp(), randModeVarp, fl));
        }
        if (distBoundRefsModeVar(nodep)) {
            nodep->v3warn(E_UNSUPPORTED,
                          "Unsupported: 'rand_mode' on a variable used inside this form of"
                          " 'dist' expression");
        }
        // Constants and remaining forms re-draw only if a rand var is inside.
        return new AstConst{fl, AstConst::BitTrue{}, distBoundRefsRandVar(nodep)};
    }

    // Membership union of the dist set, with runtime-zero weights excluded.
    AstConstraintExpr* buildFrozenMembership(AstDist* distp,
                                             const std::vector<DistBucket>& buckets,
                                             bool stateOperand = false) {
        FileLine* const fl = distp->fileline();
        AstNodeExpr* unionExprp = nullptr;
        for (const auto& bucket : buckets) {
            AstNodeExpr* termp = newDistMembershipTerm(distp, bucket.rangep);
            // A weight that is zero only at runtime excludes the bucket's values too.
            const bool runtimeWeight
                = stateOperand
                      ? !bucket.literalWeight
                      : bucket.weightExprp->exists([](const AstNodeVarRef*) { return true; });
            if (runtimeWeight) {
                AstNeq* const nzp = new AstNeq{fl, bucket.weightExprp->cloneTreePure(false),
                                               new AstConst{fl, AstConst::Unsized64{}, 0}};
                // A weight is read before the solve, so only the value can be random
                nzp->user1(termp->user1());
                termp = new AstLogAnd{fl, termp, nzp};
                termp->user1(nzp->user1());
            }
            if (unionExprp) {
                const bool dependent = unionExprp->user1() || termp->user1();
                unionExprp = new AstLogOr{fl, unionExprp, termp};
                unionExprp->user1(dependent);
            } else {
                unionExprp = termp;
            }
        }
        AstConstraintExpr* const exprp = new AstConstraintExpr{fl, unionExprp};
        exprp->user4(true);
        return exprp;
    }

    // Weighted chain while the dist value can still be freshly drawn, membership
    // once it is frozen; membership only when it can never be re-drawn.
    AstNodeConstraintItem* gateFrozenDist(AstNodeConstraintItem* chainp, AstDist* distp,
                                          const std::vector<DistBucket>& buckets,
                                          AstVar* randModeVarp) {
        FileLine* const fl = distp->fileline();
        AstNodeExpr* gatep = newDistGate(distp->exprp(), randModeVarp, fl);
        if (VN_IS(gatep, Const)) {
            const bool drawable = !VN_AS(gatep, Const)->isZero();
            VL_DO_DANGLING(pushDeletep(gatep), gatep);
            if (drawable) return chainp;
            VL_DO_DANGLING(pushDeletep(chainp), chainp);
            return buildFrozenMembership(distp, buckets);
        }
        return new AstConstraintIf{fl, gatep, chainp, buildFrozenMembership(distp, buckets)};
    }

    AstNodeExpr* newUniformRangePick(AstDist* distp, const AstInsideRange* irp) {
        FileLine* const fl = distp->fileline();
        AstNodeExpr* const distExprCopyp = distp->exprp()->cloneTreePure(false);
        const int distWidth = distp->exprp()->width();
        const AstConst* const lopCp = VN_CAST(irp->lhsp(), Const);
        const AstConst* const hipCp = VN_CAST(irp->rhsp(), Const);
        AstNodeExpr* rangeSzp;
        if (lopCp && hipCp) {
            const uint64_t rsz = distBoundQuad(hipCp) - distBoundQuad(lopCp) + 1;
            rangeSzp = new AstConst{fl, AstConst::Unsized64{}, rsz};
        } else {
            const bool isSigned = irp->lhsp()->isSigned();
            AstNodeExpr* const lo64p
                = isSigned ? static_cast<AstNodeExpr*>(
                                 new AstExtendS{fl, irp->lhsp()->cloneTreePure(false), 64})
                           : static_cast<AstNodeExpr*>(
                                 new AstExtend{fl, irp->lhsp()->cloneTreePure(false), 64});
            AstNodeExpr* const hi64p
                = isSigned ? static_cast<AstNodeExpr*>(
                                 new AstExtendS{fl, irp->rhsp()->cloneTreePure(false), 64})
                           : static_cast<AstNodeExpr*>(
                                 new AstExtend{fl, irp->rhsp()->cloneTreePure(false), 64});
            rangeSzp = new AstAdd{fl, new AstConst{fl, AstConst::Unsized64{}, 1ULL},
                                  new AstSub{fl, hi64p, lo64p}};
        }
        AstNodeExpr* const rand64p = new AstRand{fl, nullptr, false};
        rand64p->dtypeSetUInt64();
        // A 64-bit size of 0 is a range holding all 2^64 values
        const bool narrow = irp->lhsp()->width() <= 64;
        const AstConst* const sizeConstp = VN_CAST(rangeSzp, Const);
        AstNodeExpr* offset64p = rand64p;
        if (narrow && sizeConstp && sizeConstp->isZero()) {
            VL_DO_DANGLING(rangeSzp->deleteTree(), rangeSzp);
        } else {
            offset64p = new AstModDiv{fl, rand64p, rangeSzp};
            if (narrow && !sizeConstp) {
                AstNodeExpr* const fullRandp = new AstRand{fl, nullptr, false};
                fullRandp->dtypeSetUInt64();
                offset64p = new AstCond{fl,
                                        new AstEq{newBoundCompareFl(fl),
                                                  new AstConst{fl, AstConst::Unsized64{}, 0},
                                                  rangeSzp->cloneTreePure(false)},
                                        fullRandp, offset64p};
            }
        }
        // A C cast cannot widen past 64 bits
        AstNodeExpr* const offsetp
            = distWidth > 64 ? static_cast<AstNodeExpr*>(new AstExtend{fl, offset64p, distWidth})
                             : new AstCCast{fl, offset64p, distWidth};
        AstNodeExpr* const valuep = new AstAdd{fl, irp->lhsp()->cloneTreePure(false), offsetp};
        AstNodeExpr* const eqp = new AstEq{fl, distExprCopyp, valuep};
        eqp->user1(true);
        return eqp;
    }

    // Soft weighted bucket chain: select a bucket by bucketVar against cumulative weights.
    AstConstraintExpr* buildWeightedBucketChain(AstDist* distp,
                                                const std::vector<DistBucket>& buckets,
                                                AstVar* bucketVarp,
                                                const std::vector<AstNodeExpr*>& cumSums) {
        FileLine* const fl = distp->fileline();
        AstNodeExpr* chainp = nullptr;
        for (int i = static_cast<int>(buckets.size()) - 1; i >= 0; --i) {
            AstNodeExpr* constraintExprp;
            const AstInsideRange* const irp = VN_CAST(buckets[i].rangep, InsideRange);
            if (irp && (distBoundRefsRandVar(irp->lhsp()) || distBoundRefsRandVar(irp->rhsp()))) {
                constraintExprp = newDistRangeMembership(distp, irp);
            } else if (irp) {
                constraintExprp = newUniformRangePick(distp, irp);
            } else if (buckets[i].pickp) {
                constraintExprp = buckets[i].pickp;
            } else {
                constraintExprp = newDistMembershipTerm(distp, buckets[i].rangep);
            }
            if (!chainp) {
                chainp = constraintExprp;
            } else {
                AstNodeExpr* const condp
                    = new AstLte{fl, new AstVarRef{fl, bucketVarp, VAccess::READ}, cumSums[i]};
                condp->user1(true);
                chainp = new AstCond{fl, condp, constraintExprp, chainp};
                chainp->user1(true);
            }
        }
        AstConstraintExpr* const chainExprp = new AstConstraintExpr{fl, chainp};
        chainExprp->isSoft(true);
        return chainExprp;
    }

    // Conditions of the constraint ifs above a dist, and the item after which its soft pick goes
    struct DistGuards final {
        std::vector<std::pair<AstNodeExpr*, bool>> conds;  // Condition, and whether in its else
        AstNode* lastp = nullptr;  // Last item placed after the outermost if
    };

    void lowerDistUnderIf(AstTask* taskp, AstConstraintIf* cifp, AstVar* randModeVarp,
                          AstConstraintForeach* foreachp, DistGuards* guardsp) {
        DistGuards topGuards;
        if (!guardsp) {
            topGuards.lastp = cifp;
            guardsp = &topGuards;
        }
        guardsp->conds.emplace_back(cifp->condp(), false);
        lowerDistConstraints(taskp, cifp->thensp(), randModeVarp, foreachp, guardsp);
        guardsp->conds.back().second = true;
        lowerDistConstraints(taskp, cifp->elsesp(), randModeVarp, foreachp, guardsp);
        guardsp->conds.pop_back();
    }

    // An if folds its items into one hard constraint, so the soft pick of a dist under it is
    // placed after the outermost if, guarded by the same conditions (IEEE 1800-2023 18.5.4)
    void hoistDistPick(AstNodeConstraintItem* chainp, DistGuards* guardsp) {
        // A dist gated by rand_mode is one hard constraint, as outside an if
        AstConstraintExpr* const pickp = VN_CAST(chainp, ConstraintExpr);
        if (!pickp || !pickp->isSoft()) return;
        FileLine* const fl = chainp->fileline();
        AstNodeExpr* exprp = pickp->unlinkFrBack()->exprp()->unlinkFrBack();
        for (auto it = guardsp->conds.rbegin(); it != guardsp->conds.rend(); ++it) {
            AstNodeExpr* condp = it->first->cloneTreePure(false);
            if (it->second) {
                AstNodeExpr* const notp = new AstLogNot{fl, condp};
                notp->user1(condp->user1());
                condp = notp;
            }
            exprp = new AstLogIf{fl, condp, exprp};
            exprp->dtypeSetBit();
            exprp->user1(true);
        }
        AstConstraintExpr* const softp = new AstConstraintExpr{fl, exprp};
        softp->isSoft(true);
        VL_DO_DANGLING(pushDeletep(pickp), pickp);
        guardsp->lastp->addNextHere(softp);
        guardsp->lastp = softp;
    }

    // Replace AstDist with weighted bucket selection via AstConstraintIf chain.
    // Supports both constant and variable weight expressions.
    void lowerDistConstraints(AstTask* taskp, AstNodeConstraintItem* constrItemsp,
                              AstVar* randModeVarp, AstConstraintForeach* foreachp = nullptr,
                              DistGuards* guardsp = nullptr) {
        // When inside a foreach, bucket preamble stmts are stored in foreachp->user3p()
        // (as a linked list) so visit(AstConstraintForeach*) can inject them into the
        // real AstForeach body. Outside a foreach, they go directly into taskp. The
        // variables are always declared in taskp, assigned before use in each iteration.
        AstNodeStmt* foreachTailp = nullptr;
        auto addStmt = [&](AstNodeStmt* nodep) {
            if (foreachp) {
                if (!foreachTailp) {
                    foreachp->user3p(nodep);
                    foreachTailp = nodep;
                } else {
                    foreachTailp->addNext(nodep);
                    foreachTailp = nodep;
                }
            } else {
                taskp->addStmtsp(nodep);
            }
        };

        for (AstNodeConstraintItem* const itemp : VNList<AstNodeConstraintItem>{constrItemsp}) {
            // dist can appear inside an if/else or foreach constraint.
            if (AstConstraintIf* const cifp = VN_CAST(itemp, ConstraintIf)) {
                lowerDistUnderIf(taskp, cifp, randModeVarp, foreachp, guardsp);
                continue;
            }
            if (AstConstraintForeach* const cfep = VN_CAST(itemp, ConstraintForeach)) {
                lowerDistConstraints(taskp, cfep->bodyp(), randModeVarp, cfep);
                continue;
            }

            AstConstraintExpr* const constrExprp = VN_CAST(itemp, ConstraintExpr);
            if (!constrExprp) continue;

            // `cond -> x dist {...}` parses as ConstraintExpr(LogIf(cond, Dist)).
            // This pass only scans ConstraintExpr/If/Foreach for Dist, so lift the
            // LogIf chain into nested ConstraintIf first. Chains like
            // `a -> b -> dist` nest accordingly.
            if (AstLogIf* const topLogIfp = VN_CAST(constrExprp->exprp(), LogIf)) {
                AstNode* chainEndp = topLogIfp->rhsp();
                while (AstLogIf* const innerp = VN_CAST(chainEndp, LogIf)) {
                    chainEndp = innerp->rhsp();
                }
                if (VN_IS(chainEndp, Dist)) {
                    AstConstraintIf* const liftedp = liftLogIfChainToConstraintIf(topLogIfp);
                    constrExprp->replaceWith(liftedp);
                    VL_DO_DANGLING(pushDeletep(constrExprp), constrExprp);
                    lowerDistUnderIf(taskp, liftedp, randModeVarp, foreachp, guardsp);
                    continue;
                }
            }

            AstDist* const distp = VN_CAST(constrExprp->exprp(), Dist);
            if (!distp) continue;

            FileLine* const fl = distp->fileline();
            if (distRangeTooWide(distp)) {
                distp->v3warn(E_UNSUPPORTED, "Unsupported: dist range wider than 64 bits with a"
                                             " variable bound or a bound above 64 bits");
                AstConstraintExpr* const truep
                    = new AstConstraintExpr{fl, new AstConst{fl, AstConst::BitTrue{}}};
                constrExprp->replaceWith(truep);
                VL_DO_DANGLING(pushDeletep(constrExprp), constrExprp);
                continue;
            }

            std::vector<DistBucket> buckets = collectDistBuckets(distp);

            // Without a random variable only the value can be checked
            if (!distp->exprp()->user1()) {
                distp->v3warn(NONSTD, "Non-standard 'dist' on an expression without a random "
                                      "variable, treating as 'inside' (IEEE 1800-2023 18.5.3)");
                // As for inside, a bound at the limit of the type makes a comparison constant
                fl->modifyWarnOff(V3ErrorCode::UNSIGNED, true);
                fl->modifyWarnOff(V3ErrorCode::CMPCONST, true);
                // A value with a zero weight is outside the set (IEEE 1800-2023 18.5.4)
                AstConstraintExpr* const checkp
                    = buckets.empty()
                          ? new AstConstraintExpr{fl, new AstConst{fl, AstConst::BitFalse{}}}
                          : buildFrozenMembership(distp, buckets, true);
                // A soft check that fails is dropped (IEEE 1800-2023 18.5.13)
                checkp->isSoft(constrExprp->isSoft());
                constrExprp->replaceWith(checkp);
                VL_DO_DANGLING(pushDeletep(constrExprp), constrExprp);
                for (auto& bucket : buckets) {
                    VL_DO_DANGLING(pushDeletep(bucket.weightExprp), bucket.weightExprp);
                }
                continue;
            }

            if (buckets.empty()) {
                // All weights are zero: dist is vacuously true (unconstrained)
                AstConstraintExpr* const truep
                    = new AstConstraintExpr{fl, new AstConst{fl, AstConst::BitTrue{}}};
                constrExprp->replaceWith(truep);
                VL_DO_DANGLING(pushDeletep(constrExprp), constrExprp);
                continue;
            }

            AstConstraintExpr* const membershipp = buildDistMembership(distp, buckets);

            // Build totalWeight expression: w[0] + w[1] + ... + w[N-1]
            AstNodeExpr* totalWeightExprp = nullptr;
            for (auto& bucket : buckets) {
                if (!totalWeightExprp) {
                    totalWeightExprp = bucket.weightExprp->cloneTreePure(false);
                } else {
                    totalWeightExprp = new AstAdd{fl, totalWeightExprp,
                                                  bucket.weightExprp->cloneTreePure(false)};
                    totalWeightExprp->dtypeSetUInt64();
                }
            }

            // Store totalWeight in temp var (evaluated once, used twice)
            const int distId = m_distNum++;
            const std::string totalName = "__Vdist_total" + cvtToStr(distId);
            AstVar* const totalVarp
                = new AstVar{fl, VVarType::BLOCKTEMP, totalName, taskp->findUInt64DType()};
            totalVarp->noSubst(true);
            totalVarp->lifetime(VLifetime::AUTOMATIC_EXPLICIT);
            totalVarp->funcLocal(true);
            totalVarp->isInternal(true);
            taskp->addDeclsp(totalVarp);
            addStmt(
                new AstAssign{fl, new AstVarRef{fl, totalVarp, VAccess::WRITE}, totalWeightExprp});

            // bucketVar = (rand64() % totalWeight) + 1
            const std::string bucketName = "__Vdist_bucket" + cvtToStr(distId);
            AstVar* const bucketVarp
                = new AstVar{fl, VVarType::BLOCKTEMP, bucketName, taskp->findUInt64DType()};
            bucketVarp->noSubst(true);
            bucketVarp->lifetime(VLifetime::AUTOMATIC_EXPLICIT);
            bucketVarp->funcLocal(true);
            bucketVarp->isInternal(true);
            taskp->addDeclsp(bucketVarp);

            AstNodeExpr* const randp = newDistRand64(distp);
            addStmt(new AstAssign{
                fl, new AstVarRef{fl, bucketVarp, VAccess::WRITE},
                new AstAdd{
                    fl, new AstConst{fl, AstConst::Unsized64{}, 1},
                    new AstModDiv{fl, randp, new AstVarRef{fl, totalVarp, VAccess::READ}}}});

            // Build cumulative sum expressions forward: cumSum[i] = w[0]+...+w[i]
            std::vector<AstNodeExpr*> cumSums;
            AstNodeExpr* runningSump = nullptr;
            for (size_t i = 0; i < buckets.size(); ++i) {
                if (!runningSump) {
                    runningSump = buckets[i].weightExprp->cloneTreePure(false);
                } else {
                    runningSump = new AstAdd{fl, runningSump,
                                             buckets[i].weightExprp->cloneTreePure(false)};
                    runningSump->dtypeSetUInt64();
                }
                cumSums.push_back(runningSump->cloneTreePure(true));
            }

            AstNodeConstraintItem* chainp
                = buildWeightedBucketChain(distp, buckets, bucketVarp, cumSums);

            chainp = gateFrozenDist(chainp, distp, buckets, randModeVarp);

            constrExprp->replaceWith(chainp);
            VL_DO_DANGLING(pushDeletep(constrExprp), constrExprp);
            // Hard membership precedes the soft bucket chain in the constraint list.
            chainp->addHereThisAsNext(membershipp);
            if (guardsp) hoistDistPick(chainp, guardsp);

            // Clean up nodes used only as clone templates (never inserted into tree)
            for (auto& bucket : buckets) {
                VL_DO_DANGLING(pushDeletep(bucket.weightExprp), bucket.weightExprp);
            }
            VL_DO_DANGLING(pushDeletep(runningSump), runningSump);
            // Last cumSum is unused (last bucket is unconditional default)
            pushDeletep(cumSums.back());
        }
    }

    static bool isDynArrOfClassTypeRecurse(const AstNodeDType* const dtypep) {
        const AstNodeDType* const refp = dtypep->skipRefp();
        if (VN_IS(refp, DynArrayDType) || VN_IS(refp, QueueDType)) {
            return isDynArrOfClassTypeRecurse(refp->subDTypep());
        } else if (VN_IS(refp, ClassRefDType)) {
            return true;
        }
        return false;
    }

    // Add write_var calls for each array element after resizing it with array-size constraint
    void addArrayElemRefresh(FileLine* const fl, AstVar* const arrVarp, AstFunc* const randomizep,
                             AstVar* const genp) {
        AstNodeModule* const genModp = VN_AS(genp->user2p(), NodeModule);
        // Array elements of class data type are passed to the solver as separate
        // variables, so passing the original array variable is redundant, because it
        // won't be referenced
        const uint32_t unpackedDims = arrVarp->dtypep()->dimensions(false).second;
        if (isDynArrOfClassTypeRecurse(arrVarp->dtypep())) {
            if (unpackedDims > 1) {
                arrVarp->v3warn(E_UNSUPPORTED,
                                "Unsupported: Nested array element access in global constraint");
            }
            return;
        }
        AstCMethodHard* const methodp
            = new AstCMethodHard{fl, new AstVarRef{fl, genModp, genp, VAccess::READWRITE},
                                 VCMethod::RANDOMIZER_WRITE_VAR};
        methodp->dtypeSetVoid();

        AstNodeModule* const classp = VN_AS(arrVarp->user2p(), NodeModule);
        AstVarRef* const varRefp = new AstVarRef{fl, classp, arrVarp, VAccess::WRITE};
        varRefp->classOrPackagep(classp);
        methodp->addPinsp(varRefp);

        const size_t width = SmtUtil::arrayElementDTypep(arrVarp->dtypep())->width();

        methodp->addPinsp(new AstConst{fl, AstConst::Unsized64{}, width});
        AstNodeExpr* const varnamep
            = new AstCExpr{fl, AstCExpr::Pure{}, "\"" + SmtUtil::varName(arrVarp->name()) + "\"",
                           arrVarp->width()};
        varnamep->dtypep(arrVarp->dtypep());
        methodp->addPinsp(varnamep);
        methodp->addPinsp(new AstConst{fl, AstConst::Unsized64{}, unpackedDims});
        const RandomizeMode rmode = {.asUQuad = arrVarp->user1()};
        if (rmode.usesMode) {
            methodp->addPinsp(new AstConst{fl, AstConst::Unsized64{}, rmode.index});
        }

        randomizep->addStmtsp(methodp->makeStmt());
    }

    AstNodeStmt* newPinSizeVariable(FileLine* const fl, AstVar* const arrVarp,
                                    AstVar* const genp) {
        return newPinVariable(fl, VN_AS(arrVarp->user4p(), Var), genp);
    }
    // Statement pinning a solver variable to the value of its member
    static AstNodeStmt* newPinVariable(FileLine* const fl, AstVar* const varp,
                                       AstVar* const genp) {
        AstNodeModule* const genModp = VN_AS(genp->user2p(), NodeModule);
        AstCMethodHard* const pinp
            = new AstCMethodHard{fl, new AstVarRef{fl, genModp, genp, VAccess::READWRITE},
                                 VCMethod::RANDOMIZER_PIN_VAR};
        pinp->dtypeSetVoid();
        AstCExpr* const namep = new AstCExpr{fl, AstCExpr::Pure{}, "\"" + varp->name() + "\""};
        namep->dtypeSetUInt32();
        pinp->addPinsp(namep);
        pinp->addPinsp(
            new AstConst{fl, AstConst::Unsized64{}, static_cast<uint64_t>(varp->width())});
        // varp may live in a base class when its class is inherited; route the reference through
        // its declaring class so V3Scope can resolve it.
        AstVarRef* const varRefp = new AstVarRef{fl, varp, VAccess::READ};
        varRefp->classOrPackagep(VN_AS(varp->user2p(), NodeModule));
        pinp->addPinsp(varRefp);
        return pinp->makeStmt();
    }

    // Whether an array's size is solved: its rand_mode is on and the given condition holds
    AstNodeExpr* newSizeFreep(FileLine* fl, AstVar* arrVarp, AstVar* randModeVarp,
                              AstNodeExpr* sizeFreep) {
        const RandomizeMode rmode = {.asUQuad = arrVarp->user1()};
        if (!rmode.usesMode) return sizeFreep;
        return newGateAnd(fl, newModeBitRead(arrVarp, nullptr, randModeVarp, fl), sizeFreep);
    }

    AstNodeStmt* addFrozenSizePin(FileLine* const fl, AstVar* const arrVarp,
                                  AstFunc* const randomizep, AstVar* const genp,
                                  AstVar* const randModeVarp, AstNodeExpr* sizeFreep) {
        AstNodeStmt* const stmtsp = newFrozenSizePinp(fl, arrVarp, genp, randModeVarp, sizeFreep);
        if (!stmtsp) return nullptr;
        AstNodeStmt* const pinp = VN_AS(stmtsp->nextp(), NodeStmt);
        randomizep->addStmtsp(stmtsp);
        return pinp;
    }
    // Pin the size of an array its rand_mode disables or no enabled constraint may resize
    AstNodeStmt* newFrozenSizePinp(FileLine* const fl, AstVar* const arrVarp, AstVar* const genp,
                                   AstVar* const randModeVarp, AstNodeExpr* sizeFreep) {
        sizeFreep = newSizeFreep(fl, arrVarp, randModeVarp, sizeFreep);
        const AstConst* const constp = VN_CAST(sizeFreep, Const);
        if (constp && !constp->isZero()) {
            VL_DO_DANGLING(pushDeletep(sizeFreep), sizeFreep);
            return nullptr;
        }
        AstNodeStmt* const stmtsp = newCurrentSizeAssignp(fl, arrVarp);
        stmtsp->addNext(
            new AstIf{fl, new AstLogNot{fl, sizeFreep}, newPinSizeVariable(fl, arrVarp, genp)});
        return stmtsp;
    }

    // Set the size variable of an array to its current size
    static AstAssign* newCurrentSizeAssignp(FileLine* fl, AstVar* arrVarp) {
        AstVar* const sizeVarp = VN_AS(arrVarp->user4p(), Var);
        AstNodeModule* const arrClassp = VN_AS(arrVarp->user2p(), NodeModule);
        AstNodeModule* const sizeClassp = VN_AS(sizeVarp->user2p(), NodeModule);
        AstVarRef* const sizeWritep = new AstVarRef{fl, sizeClassp, sizeVarp, VAccess::WRITE};
        const VCMethod sizeMethod = VN_IS(arrVarp->dtypep()->skipRefp(), AssocArrayDType)
                                        ? VCMethod::ASSOC_SIZE
                                        : VCMethod::DYN_SIZE;
        AstCMethodHard* const currentSizep = new AstCMethodHard{
            fl, new AstVarRef{fl, arrClassp, arrVarp, VAccess::READ}, sizeMethod};
        currentSizep->dtypep(sizeVarp->dtypep());
        return new AstAssign{fl, sizeWritep, currentSizep};
    }

    // Give each array with conditional size references before the end item a class variable,
    // defined by an item appended to the items as whether one applies; return its generator marks
    AstNodeStmt* addSizeGuardVars(AstClass* classp, AstVar* genp, AstNode* itemsp,
                                  const AstNode* endp, const VInsertionSet<AstVar*>& arrays,
                                  std::unordered_map<const AstVar*, AstVar*>& guardVarps) {
        std::unordered_map<const AstVar*, AstVar*> sizeArrays;
        for (AstVar* const arrp : arrays) sizeArrays.emplace(VN_AS(arrp->user4p(), Var), arrp);
        std::unordered_map<const AstVar*, AstNodeExpr*> guardps;
        const ConstraintSizeGuardVisitor guardVisitor{classp,     itemsp,  endp,
                                                      sizeArrays, guardps, m_solvedSizeArrays};
        for (const auto& it : guardVisitor.capturedps()) {
            FileLine* const fl = it.first->fileline();
            AstVar* const varp = it.second;
            varp->name(m_uniqueNames.get("__Vsize_cond"));
            varp->isInternal(true);
            classp->addMembersp(varp);
            m_memberMap.insert(classp, varp);
            varp->user2p(classp);
            VNRelinker relinker;
            it.first->unlinkFrBack(&relinker);
            relinker.relink(new AstExprStmt{
                fl, new AstAssign{fl, new AstVarRef{fl, classp, varp, VAccess::WRITE}, it.first},
                new AstVarRef{fl, classp, varp, VAccess::READ}});
        }
        AstNodeStmt* marksp = nullptr;
        for (AstVar* const arrVarp : arrays) {
            AstNodeExpr* const guardp = guardps[arrVarp];
            if (!guardp) continue;
            FileLine* const fl = guardp->fileline();
            FileLine* const varFlp = new FileLine{fl};
            varFlp->warnOff(V3ErrorCode::UNUSEDSIGNAL, true);
            AstVar* const varp
                = new AstVar{varFlp, VVarType::MEMBER, m_uniqueNames.get("__Vsize_guard"),
                             classp->findBitDType()};
            varp->isInternal(true);
            classp->addMembersp(varp);
            m_memberMap.insert(classp, varp);
            varp->user2p(classp);
            guardVarps.emplace(arrVarp, varp);
            // A second solve computes calls again, so their values can differ from the first's
            if (guardp->user1() && !guardp->exists([](const AstNodeFTaskRef*) { return true; })) {
                m_solvedGuardVarps.insert(varp);
            }
            AstVarRef* const refp = new AstVarRef{fl, classp, varp, VAccess::READ};
            refp->user1(true);
            AstEq* const eqp = new AstEq{fl, refp, guardp};
            eqp->user1(true);
            itemsp->addNext(new AstConstraintExpr{fl, eqp});
            AstCMethodHard* const markp = new AstCMethodHard{
                fl, new AstVarRef{fl, VN_AS(genp->user2p(), NodeModule), genp, VAccess::READWRITE},
                VCMethod::RANDOMIZER_MARK_VAR_DEPENDENT};
            markp->addPinsp(
                new AstCExpr{fl, AstCExpr::Pure{}, "\"" + varp->name() + "\"", varp->width()});
            markp->dtypeSetVoid();
            marksp = AstNode::addNextNull(marksp, markp->makeStmt());
        }
        return marksp;
    }

    // Define the guard variables of a constraint before its items are lowered
    void addConstraintSizeGuardVars(AstClass* classp, AstConstraint* constrp, AstVar* genp) {
        if (!constrp->itemsp() || !m_sizeRefArrays.count(constrp)) return;
        const AstNode* const endp
            = m_sizeGteZerops.count(constrp) ? m_sizeGteZerops.at(constrp) : nullptr;
        AstNodeFTask* const newp = VN_AS(m_memberMap.findMember(classp, "new"), NodeFTask);
        UASSERT_OBJ(newp, classp, "No new() in class");
        newp->addStmtsp(addSizeGuardVars(classp, genp, constrp->itemsp(), endp,
                                         m_sizeRefArrays.at(constrp), m_sizeGuardVarps[constrp]));
    }

    // Whether a size reference of an array applies, as the solve computed it, else true
    static AstNodeExpr* newGuardReadp(FileLine* fl,
                                      const std::unordered_map<const AstVar*, AstVar*>& guardVarps,
                                      const AstVar* arrVarp) {
        AstVar* const varp = guardVarps.count(arrVarp) ? guardVarps.at(arrVarp) : nullptr;
        if (!varp) return new AstConst{fl, AstConst::BitTrue{}};
        return new AstVarRef{fl, VN_AS(varp->user2p(), NodeModule), varp, VAccess::READ};
    }

    // The second solve pins the size of an array with element constraints to the first solve's,
    // so it also keeps the solved conditions that decided that size
    void addGuardPin(FileLine* fl, const std::unordered_map<const AstVar*, AstVar*>& guardVarps,
                     AstVar* arrVarp, const VInsertionSet<AstVar*>& twoPhaseArrays, AstVar* genp,
                     AstNodeStmt*& repinsp) const {
        const auto it = guardVarps.find(arrVarp);
        if (it == guardVarps.end() || !m_solvedGuardVarps.count(it->second)
            || !twoPhaseArrays.exists(arrVarp)) {
            return;
        }
        repinsp = AstNode::addNextNull(repinsp, newPinVariable(fl, it->second, genp));
    }

    // Before the first solve, pin the size of each array that no enabled constraint may resize
    // (IEEE 1800-2023 18.4): of each constraint name only the most-derived one is solved, and
    // inline constraints count as enabled. Return the statements keeping, after the solve, the
    // size of each array no size reference applies to. Shadowed arrays, which share one size,
    // keep only the rand_mode pin of two-phase arrays. The second solve of a two-phase solve
    // re-solves the sizes it does not pin, so those keep their size until the statements in
    // finalKeepsp, run after it, decide them.
    AstNodeStmt* addSizePins(FileLine* fl, AstClass* classp, AstFunc* randomizep, AstVar* genp,
                             AstVar* randModeVarp, const VInsertionSet<AstVar*>& twoPhaseArrays,
                             const VInsertionSet<AstVar*>& withArrays,
                             const std::unordered_map<const AstVar*, AstVar*>& withGuardVarps,
                             AstNodeStmt*& repinsp, AstNodeStmt*& finalKeepsp) {
        VInsertionSet<AstVar*> arrays;
        std::unordered_map<AstVar*, AstNodeExpr*> sizeFreeps;
        std::unordered_map<AstVar*, AstNodeExpr*> activeps;  // Whether a size reference applies
        std::unordered_set<const AstVar*> guardedArrays;  // A size reference has a condition
        const auto addActive = [&](AstVar* arrVarp, AstNodeExpr* activep) {
            AstNodeExpr*& orp = activeps[arrVarp];
            orp = orp ? newGateOr(fl, orp, activep) : activep;
        };
        const auto addSizeFree = [&](AstVar* arrVarp, AstNodeExpr* freep) {
            const auto pair = sizeFreeps.emplace(arrVarp, freep);
            if (pair.second) {
                arrays.insert(arrVarp);
            } else {
                pair.first->second = newGateOr(fl, pair.first->second, freep);
            }
        };
        std::unordered_map<std::string, const AstConstraint*> solvedps;
        // Base classes come first, so the last constraint of each name is the most-derived
        classp->foreachMember(
            [&](AstClass*, AstConstraint* const constrp) { solvedps[constrp->name()] = constrp; });
        classp->foreachMember([&](AstClass*, AstConstraint* const constrp) {
            const auto refsIt = m_sizeRefArrays.find(constrp);
            if (refsIt == m_sizeRefArrays.end()) return;
            const bool solved = solvedps[constrp->name()] == constrp;
            const std::unordered_map<const AstVar*, AstVar*>& guardVarps
                = m_sizeGuardVarps[constrp];
            for (AstVar* const arrVarp : refsIt->second) {
                AstNodeExpr* const freep = solved ? newConstraintModeRead(classp, constrp)
                                                  : new AstConst{fl, AstConst::BitFalse{}};
                AstNodeExpr* const guardp = newGuardReadp(fl, guardVarps, arrVarp);
                if (solved && !VN_IS(guardp, Const)) guardedArrays.insert(arrVarp);
                if (solved) addGuardPin(fl, guardVarps, arrVarp, twoPhaseArrays, genp, repinsp);
                addActive(arrVarp, newGateAnd(fl, freep->cloneTreePure(false), guardp));
                addSizeFree(arrVarp, freep);
            }
        });
        for (AstVar* const arrVarp : withArrays) {
            AstNodeExpr* const guardp = newGuardReadp(fl, withGuardVarps, arrVarp);
            if (!VN_IS(guardp, Const)) guardedArrays.insert(arrVarp);
            addGuardPin(fl, withGuardVarps, arrVarp, twoPhaseArrays, genp, repinsp);
            addActive(arrVarp, guardp);
            addSizeFree(arrVarp, new AstConst{fl, AstConst::BitTrue{}});
        }
        for (AstVar* const arrVarp : twoPhaseArrays) {
            if (!sizeFreeps.count(arrVarp)) {
                addSizeFree(arrVarp, new AstConst{fl, AstConst::BitTrue{}});
            }
        }
        std::unordered_map<std::string, AstVar*> sizeNames;
        std::unordered_set<AstVar*> shadowedps;
        for (AstVar* const arrVarp : arrays) {
            const auto pair = sizeNames.emplace(arrVarp->name(), arrVarp);
            if (pair.second) continue;
            shadowedps.insert(pair.first->second);
            shadowedps.insert(arrVarp);
        }
        // Sizes relating to solved values are decided by the second solve, which solves those
        // values again; the other sizes keep the first solve's decision
        const auto decidedLater = [&](AstVar* arrVarp) {
            return !twoPhaseArrays.empty() && !twoPhaseArrays.exists(arrVarp)
                   && !shadowedps.count(arrVarp) && m_solvedSizeArrays.count(arrVarp);
        };
        const bool anyLater = std::any_of(arrays.begin(), arrays.end(), decidedLater);
        AstNodeStmt* keepsp = nullptr;
        for (AstVar* const arrVarp : arrays) {
            AstNodeExpr* sizeFreep = sizeFreeps[arrVarp];
            AstNodeExpr* const activep = activeps[arrVarp];
            if (shadowedps.count(arrVarp)) {
                VL_DO_DANGLING(pushDeletep(sizeFreep), sizeFreep);
                if (activep) VL_DO_DANGLING(pushDeletep(activep), activep);
                if (!twoPhaseArrays.exists(arrVarp)) continue;
                sizeFreep = new AstConst{fl, AstConst::BitTrue{}};
            } else if (decidedLater(arrVarp)) {
                // The second solve decides this size
                keepsp = AstNode::addNextNull(keepsp, newCurrentSizeAssignp(fl, arrVarp));
                AstNodeExpr* const freep = newSizeFreep(fl, arrVarp, randModeVarp, activep);
                finalKeepsp = AstNode::addNextNull(
                    finalKeepsp,
                    new AstIf{fl, new AstLogNot{fl, freep}, newCurrentSizeAssignp(fl, arrVarp)});
            } else if (guardedArrays.count(arrVarp) && !VN_IS(activep, Const)) {
                keepsp
                    = AstNode::addNextNull(keepsp, new AstIf{fl, new AstLogNot{fl, activep},
                                                             newCurrentSizeAssignp(fl, arrVarp)});
            } else if (activep) {
                VL_DO_DANGLING(pushDeletep(activep), activep);
            }
            // The first solve decides the other sizes, so the second solve's are not used
            if (anyLater && !decidedLater(arrVarp) && !twoPhaseArrays.exists(arrVarp)) {
                finalKeepsp
                    = AstNode::addNextNull(finalKeepsp, newCurrentSizeAssignp(fl, arrVarp));
            }
            AstNodeStmt* const pinp
                = addFrozenSizePin(fl, arrVarp, randomizep, genp, randModeVarp, sizeFreep);
            // A second solve re-solves the sizes it does not pin, so it pins these again
            if (pinp && !twoPhaseArrays.empty() && !twoPhaseArrays.exists(arrVarp)) {
                repinsp = AstNode::addNextNull(repinsp, pinp->cloneTree(false));
            }
        }
        return keepsp;
    }

    void collectSizeConstrainedArrays(AstClass* classp,
                                      VInsertionSet<AstVar*>& sizeArrayVars) const {
        while (classp) {
            const auto sizeArraysIt = m_sizeConstrainedArrays.find(classp);
            if (sizeArraysIt != m_sizeConstrainedArrays.end()) {
                sizeArrayVars.insert(sizeArraysIt->second.begin(), sizeArraysIt->second.end());
            }
            classp = classp->extendsp() ? classp->extendsp()->classp() : nullptr;
        }
    }

    static void copyVariableRegistrations(AstFunc* const sourcep, AstFunc* const targetp) {
        for (AstNodeStmt* const stmtp : sourcep->stmtspList()) {
            bool hasRegistration = false;
            bool foundClearConstraints = false;
            // stmtp is possibly begin containing a few statements
            stmtp->foreach([&](AstCMethodHard* methodp) {
                if (methodp->method() == VCMethod::RANDOMIZER_WRITE_VAR
                    || methodp->method() == VCMethod::RANDOMIZER_MARK_RANDC) {
                    hasRegistration = true;
                } else if (methodp->method() == VCMethod::RANDOMIZER_CLEARCONSTRAINTS) {
                    foundClearConstraints = true;
                }
            });
            UASSERT_OBJ(!(hasRegistration && foundClearConstraints), stmtp,
                        "Block containing both variable registration and constraint clearing");
            if (hasRegistration) targetp->addStmtsp(stmtp->cloneTree(false));
            if (foundClearConstraints) break;
        }
    }

    static AstCExpr* newSolverCallp(AstVar* const genp, const char* const methodp = "next") {
        AstCExpr* const callp = new AstCExpr{genp->fileline()};
        callp->dtypeSetBit();
        callp->add(new AstVarRef{genp->fileline(), VN_CAST(genp->user2p(), NodeModule), genp,
                                 VAccess::READWRITE});
        callp->add("."s + methodp + "(__Vm_rng)");
        return callp;
    }

    AstVar* addSizeSolvep(AstFunc* const randomizep, AstVar* const genp) {
        FileLine* const fl = randomizep->fileline();
        AstVar* const sizeOkVarp = new AstVar{fl, VVarType::BLOCKTEMP, "__Vsize_ok",
                                              randomizep->findBasicDType(VBasicDTypeKwd::BIT)};
        sizeOkVarp->funcLocal(true);
        randomizep->addDeclsp(sizeOkVarp);
        randomizep->addStmtsp(new AstAssign{fl, new AstVarRef{fl, sizeOkVarp, VAccess::WRITE},
                                            newSolverCallp(genp, "next_sizes")});
        return sizeOkVarp;
    }

    // The size retry of a randomize(): whether it runs, and each array with its size before
    struct SizeRetry final {
        AstVar* retryVarp = nullptr;
        std::vector<std::pair<AstVar*, AstVar*>> savedArrays;  // Each with its value before
    };
    static AstNodeExpr* newSavedSizep(FileLine* fl, AstVar* savedVarp) {
        AstCMethodHard* const sizep = new AstCMethodHard{
            fl, new AstVarRef{fl, savedVarp, VAccess::READ}, VCMethod::DYN_SIZE};
        sizep->dtypeSetUInt32();
        return sizep;
    }
    // Arrays whose size the constraints of the class and its base classes name
    SizeRefs classSizeRefs(AstClass* classp) const {
        SizeRefs refs;
        classp->foreachMember([&](AstClass*, AstConstraint* const constrp) {
            const auto it = m_sizeRefs.find(constrp);
            UASSERT_OBJ(it != m_sizeRefs.end(), constrp, "Constraint not lowered");
            refs.named.insert(it->second.named.begin(), it->second.named.end());
            refs.kept.insert(it->second.kept.begin(), it->second.kept.end());
            refs.hardLeftOut |= it->second.hardLeftOut;
            refs.softLeftOut |= it->second.softLeftOut;
        });
        return refs;
    }
    // When the size solve fails, solve the sizes again without the constraints iterating over
    // the arrays (IEEE 1800-2023 18.5.8.1)
    SizeRetry addSizeRetry(FileLine* fl, AstFunc* randomizep, AstVar* genp, AstVar* sizeOkVarp,
                           AstVar* randModeVarp, const VInsertionSet<AstVar*>& pinnedArrays,
                           const SizeRefs& refs) {
        SizeRetry retry;
        // Only when it leaves out a constraint, none of them soft, and no size only they name
        if (!refs.hardLeftOut || refs.softLeftOut) return retry;
        for (AstVar* const arrVarp : refs.named) {
            if (!refs.kept.exists(arrVarp)) return retry;
        }
        retry.retryVarp = new AstVar{fl, VVarType::BLOCKTEMP, "__Vsize_retry",
                                     randomizep->findBasicDType(VBasicDTypeKwd::BIT)};
        retry.retryVarp->funcLocal(true);
        randomizep->addDeclsp(retry.retryVarp);
        randomizep->addStmtsp(
            new AstAssign{fl, new AstVarRef{fl, retry.retryVarp, VAccess::WRITE},
                          new AstLogNot{fl, new AstVarRef{fl, sizeOkVarp, VAccess::READ}}});
        AstNodeModule* const genModp = VN_AS(genp->user2p(), NodeModule);
        AstNodeStmt* stmtsp = nullptr;
        for (AstVar* const arrVarp : refs.named) {
            if (VN_IS(arrVarp->dtypep()->skipRefp(), AssocArrayDType)) continue;
            AstVar* const savedVarp = new AstVar{
                fl, VVarType::BLOCKTEMP, m_uniqueNames.get("__Vsize_saved"), arrVarp->dtypep()};
            savedVarp->funcLocal(true);
            randomizep->addDeclsp(savedVarp);
            AstNodeModule* const arrClassp = VN_AS(arrVarp->user2p(), NodeModule);
            stmtsp = AstNode::addNextNull(
                stmtsp, new AstAssign{fl, new AstVarRef{fl, savedVarp, VAccess::WRITE},
                                      new AstVarRef{fl, arrClassp, arrVarp, VAccess::READ}});
            AstCMethodHard* const markp
                = new AstCMethodHard{fl, new AstVarRef{fl, genModp, genp, VAccess::READWRITE},
                                     VCMethod::RANDOMIZER_SIZE_VAR};
            markp->dtypeSetVoid();
            AstCExpr* const namep
                = new AstCExpr{fl, AstCExpr::Pure{}, "\"" + arrVarp->user4p()->name() + "\""};
            namep->dtypeSetUInt32();
            markp->addPinsp(namep);
            // The retry is abandoned for a size past both its value and the array limit
            AstConst* const limitp
                = new AstConst{fl, AstConst::WidthedValue{}, 32,
                               static_cast<uint32_t>(v3Global.opt.constraintArrayLimit())};
            markp->addPinsp(new AstCond{fl, new AstGt{fl, newSavedSizep(fl, savedVarp), limitp},
                                        newSavedSizep(fl, savedVarp), limitp->cloneTree(false)});
            stmtsp->addNext(markp->makeStmt());
            if (!pinnedArrays.exists(arrVarp)) {
                stmtsp = AstNode::addNextNull(
                    stmtsp, newFrozenSizePinp(fl, arrVarp, genp, randModeVarp,
                                              new AstConst{fl, AstConst::BitTrue{}}));
            }
            retry.savedArrays.emplace_back(arrVarp, savedVarp);
        }
        stmtsp = AstNode::addNextNull(
            stmtsp, new AstAssign{fl, new AstVarRef{fl, sizeOkVarp, VAccess::WRITE},
                                  newSolverCallp(genp, "retry_sizes")});
        randomizep->addStmtsp(
            new AstIf{fl, new AstVarRef{fl, retry.retryVarp, VAccess::READ}, stmtsp});
        return retry;
    }
    // After a retried size solve, the element solve takes every size as state; the arrays and
    // their size variables are restored when the call fails, as it leaves the values unchanged
    // (IEEE 1800-2023 18.6.3)
    void addRetryPins(FileLine* fl, AstFunc* randomizep, AstVar* genp, AstVar* sizeOkVarp,
                      const SizeRetry& retry, const VInsertionSet<AstVar*>& pinnedArrays) {
        AstNodeStmt* pinsp = nullptr;
        for (const auto& arrSaved : retry.savedArrays) {
            if (pinnedArrays.exists(arrSaved.first)) continue;
            pinsp = AstNode::addNextNull(pinsp, newPinSizeVariable(fl, arrSaved.first, genp));
        }
        if (!pinsp) return;
        randomizep->addStmtsp(
            new AstIf{fl,
                      new AstLogAnd{fl, new AstVarRef{fl, retry.retryVarp, VAccess::READ},
                                    new AstVarRef{fl, sizeOkVarp, VAccess::READ}},
                      pinsp});
    }
    void addRetryRestore(FileLine* fl, AstFunc* randomizep, AstVar* sizeOkVarp,
                         AstVar* finalOkVarp, const SizeRetry& retry) {
        AstNodeStmt* restoresp = nullptr;
        for (const auto& arrSaved : retry.savedArrays) {
            AstNodeModule* const arrClassp = VN_AS(arrSaved.first->user2p(), NodeModule);
            restoresp = AstNode::addNextNull(
                restoresp,
                new AstAssign{fl, new AstVarRef{fl, arrClassp, arrSaved.first, VAccess::WRITE},
                              new AstVarRef{fl, arrSaved.second, VAccess::READ}});
            AstVar* const sizeVarp = VN_AS(arrSaved.first->user4p(), Var);
            restoresp->addNext(new AstAssign{
                fl,
                new AstVarRef{fl, VN_AS(sizeVarp->user2p(), NodeModule), sizeVarp, VAccess::WRITE},
                newSavedSizep(fl, arrSaved.second)});
        }
        if (!restoresp) return;
        AstNodeExpr* const okp = new AstLogAnd{fl, new AstVarRef{fl, sizeOkVarp, VAccess::READ},
                                               new AstVarRef{fl, finalOkVarp, VAccess::READ}};
        randomizep->addStmtsp(
            new AstIf{fl,
                      new AstLogAnd{fl, new AstVarRef{fl, retry.retryVarp, VAccess::READ},
                                    new AstLogNot{fl, okp}},
                      restoresp});
    }

    // Rebuild constraints after resize
    void addConstraintRebuild(AstFunc* const randomizep, AstVar* const setupGenp,
                              AstVar* const solveGenp, const VInsertionSet<AstVar*>& sizeArrayVars,
                              AstNodeStmt* const setupStmtsp) {
        FileLine* const fl = randomizep->fileline();
        for (AstVar* const arrVarp : sizeArrayVars) {
            addArrayElemRefresh(fl, arrVarp, randomizep, setupGenp);
        }
        randomizep->addStmtsp(implementConstraintsClear(fl, setupGenp));
        randomizep->addStmtsp(setupStmtsp);
        for (AstVar* const arrVarp : sizeArrayVars) {
            randomizep->addStmtsp(newPinSizeVariable(fl, arrVarp, solveGenp));
        }
    }

public:
    // CONSTRUCTORS
    SolverSmtLowering(VMemberMap& memberMap, V3UniqueNames& uniqueNames,
                      const RandModeVars& modeVars, VNDeleter& deleter)
        : V3SolverLowering{memberMap, uniqueNames, modeVars, deleter} {
        SolverSizedArrayVisitor{v3Global.rootp(), m_sizedVarps};
        SolverWithSolvedVisitor{v3Global.rootp(), m_withSolvedVars};
    }
    ~SolverSmtLowering() override = default;

    // V3SolverLowering
    void prepareClass(AstClass* classp) override { createRandomGenerator(classp); }
    void startClass(AstClass*) override {
        m_writtenVars.clear();  // Each class has its own set of written variables
    }
    // Whether the size is in an unconditional, hard, top-level 'size() == constant' of a
    // constraint that constraint_mode() never disables, so it is fixed in every solve
    static bool isAlwaysActiveSize(const AstConstraint* constrp, const AstCMethodHard* sizep) {
        const RandomizeMode mode = {.asUQuad = constrp->user1()};
        const AstEq* const eqp = VN_CAST(sizep->aboveLoopp(), Eq);
        if (mode.usesMode || !eqp
            || !VN_IS(sizep == eqp->lhsp() ? eqp->rhsp() : eqp->lhsp(), Const)) {
            return false;
        }
        const AstConstraintExpr* const exprp = VN_CAST(eqp->aboveLoopp(), ConstraintExpr);
        return exprp && !exprp->isSoft() && exprp->aboveLoopp() == constrp;
    }
    void lowerConstraintMethod(AstNodeModule* modp, AstConstraint* constrp,
                               AstCMethodHard* nodep) override {
        // Replace '.size()' of a constrained array with a solver size variable
        FileLine* const fl = nodep->fileline();
        if (nodep->fromp()->user1() && !SmtUtil::isSolveBeforeItem(nodep)
            && (nodep->method() == VCMethod::ASSOC_SIZE
                || nodep->method() == VCMethod::DYN_SIZE)) {
            AstClass* const classp = VN_AS(modp, Class);
            AstVarRef* const queueVarRefp = VN_CAST(nodep->fromp(), VarRef);
            if (!queueVarRefp) {
                // Warning from ConstraintExprVisitor will be thrown
                return;
            }
            AstVar* const queueVarp = queueVarRefp->varp();
            if (!VN_IS(queueVarp->dtypep()->skipRefp(), AssocArrayDType)) {
                m_sizeRefArrays[constrp].insert(queueVarp);
            }
            bool wasCreated = false;
            AstVar* const sizeVarp
                = createOrGetSizeVar(classp, queueVarp, fl, nodep->findIntDType(), wasCreated);
            if (wasCreated) {
                // Associative arrays have no resize(); only generate resize
                // for dynamic arrays and queues
                if (!VN_IS(queueVarp->dtypep()->skipRefp(), AssocArrayDType)) {
                    AstTask* resizerTaskp = VN_AS(constrp->user3p(), Task);
                    if (!resizerTaskp) {
                        resizerTaskp = newResizeConstrainedArrayTask(classp, constrp->name());
                        constrp->user3p(resizerTaskp);
                    }
                    AstVarRef* const sizeVarRefp = new AstVarRef{
                        fl, VN_AS(sizeVarp->user2p(), NodeModule), sizeVarp, VAccess::READ};
                    AstCMethodHard* const resizep = new AstCMethodHard{
                        fl, nodep->fromp()->unlinkFrBack(), VCMethod::DYN_RESIZE, sizeVarRefp};
                    resizep->dtypep(nodep->findVoidDType());
                    resizerTaskp->addStmtsp(new AstStmtExpr{fl, resizep});
                }

                // Since size variable is signed int, we need additional constraint
                // to make sure it is always >= 0.
                AstConstraintExpr* const gteZerop = createSizeGteZeroConstraint(fl, sizeVarp);
                m_sizeGteZerops.emplace(constrp, gteZerop);
                constrp->addItemsp(gteZerop);
                if (AstConstraintExpr* const boundp
                    = newQueueBoundConstraintp(fl, queueVarp, sizeVarp)) {
                    constrp->addItemsp(boundp);
                }
            }
            if (isAlwaysActiveSize(constrp, nodep)) m_classSizedArrays.emplace(queueVarp);
            AstVarRef* const sizeVarRefp = new AstVarRef{fl, VN_AS(sizeVarp->user2p(), NodeModule),
                                                         sizeVarp, VAccess::READ};
            sizeVarRefp->user1(true);
            nodep->replaceWith(sizeVarRefp);
            VL_DO_DANGLING(nodep->deleteTree(), nodep);
        }
    }
    AstNodeExpr* lowerClassRandomize(AstClass* nodep, AstFunc* randomizep,
                                     AstVar* randModeVarp) override {
        m_distNum = 0;
        FileLine* const fl = nodep->fileline();
        AstNodeExpr* beginValp = nullptr;
        AstVar* genp = SmtUtil::getRandomGenerator(nodep);
        if (genp) {
            // Phase 1: Process all constraints (create tasks, run ConstraintExprVisitor)
            // Setup task refs are NOT added to setupAllTaskp here -- done in phase 2
            AstTask* const prepareArraysTaskp = createPrepareConstrainedArraysTask(nodep);
            nodep->foreachMember([&](AstClass* const classp, AstConstraint* const constrp) {
                AstTask* taskp = VN_AS(constrp->user2p(), Task);
                if (!taskp) {
                    taskp = newSetupConstraintTask(classp, constrp->name());
                    constrp->user2p(taskp);
                }

                if (AstTask* const resizeTaskp = VN_CAST(constrp->user3p(), Task)) {
                    AstTask* const resizeAllTaskp = getCreateAggrResizeTask(nodep);
                    AstTaskRef* const resizeTaskRefp
                        = new AstTaskRef{constrp->fileline(), resizeTaskp};
                    resizeTaskRefp->classOrPackagep(classp);
                    resizeAllTaskp->addStmtsp(resizeTaskRefp->makeStmt());
                }

                addConstraintSizeGuardVars(classp, constrp, genp);
                if (constrp->itemsp()) expandUniqueElementList(constrp->itemsp());
                if (constrp->itemsp()) {
                    lowerDistConstraints(taskp, constrp->itemsp(), randModeVarp);
                }
                VInsertionSet<AstVar*>& sizeArrays = m_sizeConstrainedArrays[classp];
                SizeSolveInfo sizeSolve{m_sizeVarArrays, m_sizeDomainps, {}};
                if (constrp->itemsp()) {
                    AstBegin* const holderp = SmtUtil::newItemsHolderp(
                        constrp->fileline(), constrp->itemsp()->unlinkFrBackWithNext());
                    taskp->addStmtsp(wrapIfConstraintMode(nodep, constrp, holderp));
                    ConstraintExprVisitor{classp,
                                          m_memberMap,
                                          holderp->declsp(),
                                          nullptr,
                                          genp,
                                          randModeVarp,
                                          m_writtenVars,
                                          m_softVarIds,
                                          m_sizedVarps,
                                          m_withSolvedVars,
                                          &m_uniqueConstraintId,
                                          m_uniqueNames,
                                          m_modeVars,
                                          randomizep,
                                          &sizeArrays,
                                          prepareArraysTaskp,
                                          &m_classSizedArrays,
                                          &sizeSolve};
                    SmtUtil::replaceWithLowered(holderp);
                }
                m_sizeRefs.emplace(constrp, sizeSolve.refs);
            });

            // Phase 2: Add setup task refs in depth order (deepest first = lowest priority)
            // Ensures outer-scope soft constraints override inner-scope (IEEE 18.5.13)
            {
                // Count nesting depth by GLOBAL_CONSTRAINT_SEPARATOR occurrences
                const auto constraintDepth = [](const AstConstraint* constrp) {
                    int depth = 0;
                    size_t pos = 0;
                    while ((pos = constrp->name().find(GLOBAL_CONSTRAINT_SEPARATOR, pos))
                           != std::string::npos) {
                        ++depth;
                        pos += std::strlen(GLOBAL_CONSTRAINT_SEPARATOR);
                    }
                    return depth;
                };
                int maxDepth = 0;
                nodep->foreachMember([&](AstClass* const, AstConstraint* const constrp) {
                    maxDepth = std::max(maxDepth, constraintDepth(constrp));
                });
                AstTask* const setupAllTaskp
                    = SmtUtil::getCreateConstraintSetupFunc(nodep, m_memberMap);
                for (int d = maxDepth; d >= 0; --d) {
                    nodep->foreachMember(
                        [&](AstClass* const classp, AstConstraint* const constrp) {
                            if (constraintDepth(constrp) != d) return;
                            AstTask* const taskp = VN_AS(constrp->user2p(), Task);
                            AstTaskRef* const setupTaskRefp
                                = new AstTaskRef{constrp->fileline(), taskp};
                            setupTaskRefp->classOrPackagep(classp);
                            setupAllTaskp->addStmtsp(setupTaskRefp->makeStmt());
                        });
                }
            }
            // For derived classes: clone write_var calls from parent's randomize()
            // and save every array that has is size-constrained array to generate
            // array element refresh later
            VInsertionSet<AstVar*> sizeArrayVars;
            if (nodep->extendsp()) {
                AstClass* parentClassp = nodep->extendsp()->classp();
                collectSizeConstrainedArrays(parentClassp, sizeArrayVars);
                while (parentClassp) {
                    AstFunc* const parentRandomizep
                        = VN_CAST(m_memberMap.findMember(parentClassp, "randomize"), Func);
                    if (parentRandomizep) copyVariableRegistrations(parentRandomizep, randomizep);
                    parentClassp
                        = parentClassp->extendsp() ? parentClassp->extendsp()->classp() : nullptr;
                }
            }
            randomizep->addStmtsp(implementConstraintsClear(fl, genp));

            const auto sizeArraysIt = m_sizeConstrainedArrays.find(nodep);
            if (sizeArraysIt != m_sizeConstrainedArrays.end()) {
                for (AstVar* const arrVarp : sizeArraysIt->second) sizeArrayVars.insert(arrVarp);
            }
            AstTask* const setupAllTaskp
                = SmtUtil::getCreateConstraintSetupFunc(nodep, m_memberMap);
            if (!sizeArrayVars.empty() && prepareArraysTaskp->stmtsp()) {
                AstNodeStmt* const preparep = (new AstTaskRef{fl, prepareArraysTaskp})->makeStmt();
                // A size-constrained array always has a preceding write_var registration.
                for (AstNode* const stmtp : randomizep->stmtspList()) {  // LCOV_EXCL_BR_LINE
                    bool writesArray = false;
                    stmtp->foreach([&](AstCMethodHard* methodp) {
                        writesArray |= methodp->method() == VCMethod::RANDOMIZER_WRITE_VAR;
                    });
                    if (!writesArray) continue;
                    stmtp->addHereThisAsNext(preparep);
                    break;
                }
            }
            AstTaskRef* const setupTaskRefp = new AstTaskRef{fl, setupAllTaskp};
            randomizep->addStmtsp(setupTaskRefp->makeStmt());
            AstNodeStmt* repinsp = nullptr;
            AstNodeStmt* finalKeepsp = nullptr;
            AstNodeStmt* const keepsp = addSizePins(fl, nodep, randomizep, genp, randModeVarp,
                                                    sizeArrayVars, {}, {}, repinsp, finalKeepsp);

            if (!sizeArrayVars.empty()) {
                AstVar* const sizeOkVarp = addSizeSolvep(randomizep, genp);
                const SizeRetry retry
                    = addSizeRetry(fl, randomizep, genp, sizeOkVarp, randModeVarp, sizeArrayVars,
                                   classSizeRefs(nodep));
                // Sizes no reference applies to are kept on the path without a size retry
                if (keepsp) {
                    if (retry.retryVarp) {
                        randomizep->addStmtsp(new AstIf{
                            fl,
                            new AstLogNot{fl, new AstVarRef{fl, retry.retryVarp, VAccess::READ}},
                            keepsp});
                    } else {
                        randomizep->addStmtsp(keepsp);
                    }
                }
                AstTask* const resizeAllTaskp
                    = VN_AS(m_memberMap.findMember(nodep, "__Vresize_constrained_arrays"), Task);
                if (resizeAllTaskp) {
                    randomizep->addStmtsp(
                        new AstIf{fl, new AstVarRef{fl, sizeOkVarp, VAccess::READ},
                                  (new AstTaskRef{fl, resizeAllTaskp})->makeStmt(), nullptr});
                }
                addConstraintRebuild(randomizep, genp, genp, sizeArrayVars,
                                     (new AstTaskRef{fl, setupAllTaskp})->makeStmt());
                addRetryPins(fl, randomizep, genp, sizeOkVarp, retry, sizeArrayVars);
                randomizep->addStmtsp(repinsp);

                AstVar* const finalOkVarp = new AstVar{fl, VVarType::BLOCKTEMP, "__Vfinal_ok",
                                                       nodep->findBasicDType(VBasicDTypeKwd::BIT)};
                finalOkVarp->funcLocal(true);
                randomizep->addDeclsp(finalOkVarp);
                randomizep->addStmtsp(new AstAssign{
                    fl, new AstVarRef{fl, finalOkVarp, VAccess::WRITE}, newSolverCallp(genp)});
                addRetryRestore(fl, randomizep, sizeOkVarp, finalOkVarp, retry);
                // The second solve decides the sizes it does not pin, on the path without a size
                // retry
                if (finalKeepsp) {
                    UASSERT_OBJ(resizeAllTaskp, nodep, "Sized array without resize task");
                    finalKeepsp = AstNode::addNextNull(
                        finalKeepsp, (new AstTaskRef{fl, resizeAllTaskp})->makeStmt());
                    AstNodeExpr* condp
                        = new AstAnd{fl, new AstVarRef{fl, sizeOkVarp, VAccess::READ},
                                     new AstVarRef{fl, finalOkVarp, VAccess::READ}};
                    if (retry.retryVarp) {
                        condp = new AstAnd{
                            fl, condp,
                            new AstLogNot{fl, new AstVarRef{fl, retry.retryVarp, VAccess::READ}}};
                    }
                    randomizep->addStmtsp(new AstIf{fl, condp, finalKeepsp});
                }

                beginValp = new AstAnd{fl, new AstVarRef{fl, sizeOkVarp, VAccess::READ},
                                       new AstVarRef{fl, finalOkVarp, VAccess::READ}};
            } else {
                if (keepsp) m_sizeKeepps.emplace(nodep, keepsp);
                beginValp = newSolverCallp(genp);
            }
            if (randModeVarp) {
                AstNodeModule* const randModeClassp = VN_AS(randModeVarp->user2p(), Class);
                AstNodeFTask* const newp
                    = VN_AS(m_memberMap.findMember(randModeClassp, "new"), NodeFTask);
                UASSERT_OBJ(newp, randModeClassp, "No new() in class");
                addSetRandMode(newp, genp, randModeVarp);
            }
            if (AstVar* const staticRandModeVarp = getStaticRandModeVar(nodep)) {
                // Wire the shared static rand_mode queue into the class generator.
                AstNodeFTask* const newp = VN_AS(m_memberMap.findMember(nodep, "new"), NodeFTask);
                UASSERT_OBJ(newp, nodep, "No new() in class");
                addSetStaticRandMode(newp, genp, staticRandModeVarp);
            }
        } else {
            beginValp = new AstConst{fl, AstConst::WidthedValue{}, 32, 1};
        }

        addUpdateRandVarsBody(nodep, randomizep);
        return beginValp;
    }
    void addAfterClassSolve(AstClass* nodep, AstFunc* randomizep) override {
        const auto sizeArraysIt = m_sizeConstrainedArrays.find(nodep);
        const bool needsSizePhase
            = sizeArraysIt != m_sizeConstrainedArrays.end() && !sizeArraysIt->second.empty();
        const auto keepIt = m_sizeKeepps.find(nodep);
        if (keepIt != m_sizeKeepps.end()) {
            randomizep->addStmtsp(keepIt->second);
            m_sizeKeepps.erase(keepIt);
        }
        // Size-only resize fallback (no element constraint, so no two-pass phase).
        // Must run after the solver .next() that sets the size variable.
        if (needsSizePhase) return;
        if (AstTask* const resizeAllTaskp
            = VN_AS(m_memberMap.findMember(nodep, "__Vresize_constrained_arrays"), Task)) {
            AstTaskRef* const resizeTaskRefp = new AstTaskRef{nodep->fileline(), resizeAllTaskp};
            randomizep->addStmtsp(resizeTaskRefp->makeStmt());
        }
    }
    void lowerInlineRandomize(AstNodeFTaskRef* nodep, AstClass* classp, AstFunc* randomizeFuncp,
                              AstNode* capturedTreep, const AstVar* thisVarp,
                              AstNodeExpr* basicRandomizeFuncCallp) override {
        AstVar* const classGenp = SmtUtil::getRandomGenerator(classp);
        AstVar* const localGenp
            = new AstVar{nodep->fileline(), VVarType::BLOCKTEMP, "randomizer",
                         classp->findBasicDType(VBasicDTypeKwd::RANDOM_GENERATOR)};
        localGenp->funcLocal(true);

        // Add constraints clearing code
        if (classGenp) {
            // Clone write_var calls from main randomize() for path-connected variables
            AstFunc* const mainRandomizep
                = VN_CAST(m_memberMap.findMember(classp, "randomize"), Func);
            if (mainRandomizep) copyVariableRegistrations(mainRandomizep, randomizeFuncp);
            randomizeFuncp->addStmtsp(
                implementConstraintsClear(randomizeFuncp->fileline(), classGenp));
        }

        randomizeFuncp->addDeclsp(localGenp);

        // Copy (derive) class constraints if present
        if (classGenp) {
            AstTask* const constrSetupFuncp
                = SmtUtil::getCreateConstraintSetupFunc(classp, m_memberMap);
            AstTaskRef* const callp = new AstTaskRef{nodep->fileline(), constrSetupFuncp};
            randomizeFuncp->addStmtsp(callp->makeStmt());
            randomizeFuncp->addStmtsp(new AstAssign{
                nodep->fileline(), new AstVarRef{nodep->fileline(), localGenp, VAccess::WRITE},
                new AstVarRef{nodep->fileline(), VN_AS(classGenp->user2p(), NodeModule), classGenp,
                              VAccess::READ}});
        }

        // Set rand mode if present (not needed if classGenp exists and was copied)
        AstVar* const randModeVarp = RandModeVars::randModeVarp(classp);
        if (!classGenp && randModeVarp) addSetRandMode(randomizeFuncp, localGenp, randModeVarp);
        if (!classGenp) {
            if (AstVar* const sVarp = getStaticRandModeVar(classp)) {
                addSetStaticRandMode(randomizeFuncp, localGenp, sVarp);
            }
        }

        // Generate constraint setup code and a hardcoded call to the solver
        AstBegin* const holderp = SmtUtil::newItemsHolderp(nodep->fileline(), capturedTreep);
        AstBegin* const setupBlockp
            = new AstBegin{nodep->fileline(), "__Vsetup_constraints", holderp, true};
        randomizeFuncp->addStmtsp(setupBlockp);

        // Pre-scan captured tree for .size on dynamic/assoc arrays and replace
        // with size variables, using shared createOrGetSizeVar helper.
        // After CaptureVisitor, fromp() of .size is AstMemberRef (not VarRef),
        // so extract the underlying variable from the MemberRef chain.
        // Collect the class-wide resize call and the with-block's own resize
        // statements to run after a successful solver call.
        AstNodeStmt* resizeStmtsp = nullptr;
        if (AstTask* const resizeAllTaskp
            = VN_AS(m_memberMap.findMember(classp, "__Vresize_constrained_arrays"), Task)) {
            resizeStmtsp = (new AstTaskRef{nodep->fileline(), resizeAllTaskp})->makeStmt();
        }
        VInsertionSet<AstVar*> withSizeArrays;
        const AstNode* withGteZerop = nullptr;  // First implicit size >= 0 item
        {
            std::vector<AstCMethodHard*> sizeMethodps;
            capturedTreep->foreachAndNext([&](AstCMethodHard* methodp) {
                if ((methodp->method() == VCMethod::DYN_SIZE
                     || methodp->method() == VCMethod::ASSOC_SIZE)
                    && !SmtUtil::isSolveBeforeItem(methodp)) {
                    sizeMethodps.push_back(methodp);
                }
            });
            for (AstCMethodHard* const methodp : sizeMethodps) {
                // Extract array variable from fromp (VarRef or MemberRef after capture)
                AstVar* arrVarp = nullptr;
                AstNodeExpr* const rootExprp = methodp->fromp();
                if (AstMemberRef* memberRefp = VN_CAST(rootExprp, MemberRef)) {
                    arrVarp = memberRefp->varp();
                    while (VN_IS(memberRefp->fromp(), MemberRef)) {
                        memberRefp = VN_CAST(memberRefp->fromp(), MemberRef);
                    }
                    // Only variables that are part of object that randomize is called on shall be
                    // randomized (18.6.1), skip randomization if deepest variable is reference to
                    // __Vthis
                    const AstNodeExpr* const fromp = memberRefp->fromp();
                    if (const AstVarRef* const varRefp = VN_CAST(fromp, VarRef)) {
                        if (varRefp->varp() == thisVarp) continue;
                    } else {
                        fromp->v3warn(E_UNSUPPORTED, "Unsupported: Unsupported size constraint "
                                                     "inside 'with' statement of type "
                                                         << fromp->dtypep()->prettyTypeNameQ());
                    }
                } else if (AstVarRef* const varRefp = VN_CAST(rootExprp, VarRef)) {
                    arrVarp = varRefp->varp();
                }
                if (!arrVarp) continue;
                // Only handle rand-declared dynamic/assoc array variables
                if (!arrVarp->rand().isRandomizable()) continue;
                // Do not randomize associative array size (IEEE 18.4)
                if (VN_IS(arrVarp->dtypep()->skipRefp(), AssocArrayDType)) continue;
                FileLine* const fl = methodp->fileline();
                bool wasCreated = false;
                AstClass* const varClassp = VN_AS(arrVarp->user2p(), Class);
                if (AstClass::isClassExtendedFrom(classp, varClassp)) {
                    withSizeArrays.insert(arrVarp);
                }
                AstVar* const sizeVarp = createOrGetSizeVar(varClassp, arrVarp, fl,
                                                            methodp->findIntDType(), wasCreated);
                // arrVarp and sizeVarp may live in a base class when the
                // array is inherited; route VarRefs through their declaring
                // class so V3Scope can resolve them.
                if (wasCreated) {
                    AstNodeExpr* const resizeVarRefp = buildMemberRefExprp(rootExprp, arrVarp);
                    AstNodeExpr* const sizeExprp = buildMemberRefExprp(rootExprp, sizeVarp);
                    // Append size >= 0 constraint so ConstraintExprVisitor processes it
                    AstConstraintExpr* const gteZerop
                        = createSizeGteZeroConstraint(fl, sizeVarp, rootExprp);
                    if (!withGteZerop) withGteZerop = gteZerop;
                    capturedTreep->addNext(gteZerop);
                    if (AstConstraintExpr* const boundp
                        = newQueueBoundConstraintp(fl, arrVarp, sizeVarp, rootExprp)) {
                        capturedTreep->addNext(boundp);
                    }
                    AstCMethodHard* const resizep
                        = new AstCMethodHard{fl, resizeVarRefp, VCMethod::DYN_RESIZE, sizeExprp};
                    resizep->dtypep(methodp->findVoidDType());
                    resizeStmtsp = AstNode::addNext(resizeStmtsp, new AstStmtExpr{fl, resizep});
                }
                AstNodeExpr* const sizeNodeExprp = buildMemberRefExprp(rootExprp, sizeVarp);
                methodp->replaceWith(sizeNodeExprp);
                VL_DO_DANGLING(methodp->deleteTree(), methodp);
            }
        }

        // A pristine copy of the with-block's own constraint tree, taken before any
        // mutation, in case a size phase (below) needs to re-lower it a second time
        // against post-resize arrays.
        AstBegin* const capturedClonep = holderp->cloneTree(false);
        std::unordered_map<const AstVar*, AstVar*> withGuardVarps;
        if (AstNodeStmt* const marksp
            = addSizeGuardVars(classp, localGenp, holderp->declsp(), withGteZerop, withSizeArrays,
                               withGuardVarps)) {
            setupBlockp->addHereThisAsNext(marksp);
        }

        // Arrays that gain a size var from THIS with-block's own inline .size()==expr
        // constraint (as opposed to a class-level one) and are also referenced by a
        // unique{} constraint here; see the m_sizeConstrainedArraysp comment in
        // ConstraintExprVisitor::visit(AstConstraintUnique). Merged below with any
        // class-level size-constrained arrays.
        VInsertionSet<AstVar*> allSizeArrays;
        SizeSolveInfo withSizeSolve{m_sizeVarArrays, m_sizeDomainps, {}};
        expandUniqueElementList(holderp->declsp());
        ConstraintExprVisitor{classp,       m_memberMap,      holderp->declsp(),     setupBlockp,
                              localGenp,    randModeVarp,     m_writtenVars,         m_softVarIds,
                              m_sizedVarps, m_withSolvedVars, &m_uniqueConstraintId, m_uniqueNames,
                              m_modeVars,   nullptr,          &allSizeArrays,        nullptr,
                              nullptr,      &withSizeSolve};
        SmtUtil::replaceWithLowered(holderp);

        // A with-block touching a size-constrained array (class-level, or made so by
        // its own inline .size()==expr above) needs the same two-phase solve as the
        // plain randomize() path above: solve once to pin down sizes, resize, then
        // rebuild and solve again so unique{}/element constraints see the arrays'
        // final (post-resize) length rather than their pre-solve (usually empty) one.
        FileLine* const fl = nodep->fileline();
        collectSizeConstrainedArrays(classp, allSizeArrays);
        const bool needsSizePhase = !allSizeArrays.empty();
        AstVar* const retVarp = randomizeFuncp->fvarp();

        if (!basicRandomizeFuncCallp) {
            VL_DO_DANGLING(capturedClonep->deleteTree(), capturedClonep);
            AstCExpr* const checkCallp = new AstCExpr{fl};
            checkCallp->dtypeSetBit();
            checkCallp->add(new AstVarRef{fl, localGenp, VAccess::READWRITE});
            checkCallp->add(".next_check_only(__Vm_rng)");
            randomizeFuncp->addStmtsp(
                new AstAssign{fl, new AstVarRef{fl, retVarp, VAccess::WRITE}, checkCallp});
        } else if (needsSizePhase) {
            // Call __VBasicRand and stash its result FIRST, as its own statement,
            // before either solve. The single-statement form below (basicRandomizeFuncCallp
            // combined inline with the solver call) relies on statement hoisting emitting
            // __VBasicRand before the (one) solve call, so the solver's answer -- not
            // __VBasicRand's fallback fill of every rand array element -- is what sticks.
            // With two explicit solves as separate statements, that implicit ordering no
            // longer holds (the hoisted __VBasicRand call would land right before the LAST
            // statement that references it, i.e. after the final solve), so it is made
            // explicit here instead.
            AstVar* const basicOkVarp = new AstVar{fl, VVarType::BLOCKTEMP, "__Vbasic_ok",
                                                   classp->findBasicDType(VBasicDTypeKwd::BIT)};
            basicOkVarp->funcLocal(true);
            randomizeFuncp->addDeclsp(basicOkVarp);
            randomizeFuncp->addStmtsp(new AstAssign{
                fl, new AstVarRef{fl, basicOkVarp, VAccess::WRITE}, basicRandomizeFuncCallp});

            AstVar* const finalOkVarp = new AstVar{fl, VVarType::BLOCKTEMP, "__Vfinal_ok",
                                                   classp->findBasicDType(VBasicDTypeKwd::BIT)};
            finalOkVarp->funcLocal(true);
            randomizeFuncp->addDeclsp(finalOkVarp);

            // First pass: solve to determine sizes
            AstNodeStmt* repinsp = nullptr;
            AstNodeStmt* finalKeepsp = nullptr;
            AstNodeStmt* const keepsp
                = addSizePins(fl, classp, randomizeFuncp, localGenp, randModeVarp, allSizeArrays,
                              withSizeArrays, withGuardVarps, repinsp, finalKeepsp);
            if (finalKeepsp) {
                UASSERT_OBJ(resizeStmtsp, classp, "Sized array without resize");
                finalKeepsp = AstNode::addNextNull(finalKeepsp, resizeStmtsp->cloneTree(true));
            }
            resizeStmtsp = AstNode::addNextNull(keepsp, resizeStmtsp);
            AstVar* const sizeOkVarp = addSizeSolvep(randomizeFuncp, localGenp);
            SizeRefs refs = classSizeRefs(classp);
            refs.named.insert(withSizeSolve.refs.named.begin(), withSizeSolve.refs.named.end());
            refs.kept.insert(withSizeSolve.refs.kept.begin(), withSizeSolve.refs.kept.end());
            refs.hardLeftOut |= withSizeSolve.refs.hardLeftOut;
            refs.softLeftOut |= withSizeSolve.refs.softLeftOut;
            const SizeRetry retry = addSizeRetry(fl, randomizeFuncp, localGenp, sizeOkVarp,
                                                 randModeVarp, allSizeArrays, refs);

            // Resize constrained arrays before rebuilding constraints: both any
            // class-wide resize task (class-level size constraints) and this
            // with-block's own inline-size resize statements.
            if (resizeStmtsp) {
                AstIf* const ifp
                    = new AstIf{fl, new AstVarRef{fl, sizeOkVarp, VAccess::READ}, resizeStmtsp};
                randomizeFuncp->addStmtsp(ifp);
            }

            // Clear this call's constraints, then rebuild them fresh against the
            // resized arrays: the class's own constraints (re-copied from a freshly
            // re-run class setup, if any), and this with-block's own constraints
            // (re-lowered from the pristine clone snapshotted above).
            {
                AstCMethodHard* const clearp
                    = new AstCMethodHard{fl, new AstVarRef{fl, localGenp, VAccess::READWRITE},
                                         VCMethod::RANDOMIZER_CLEARCONSTRAINTS};
                clearp->dtypeSetVoid();
                randomizeFuncp->addStmtsp(clearp->makeStmt());
            }
            if (classGenp) {
                randomizeFuncp->addStmtsp(implementConstraintsClear(fl, classGenp));
                AstTask* const constrSetupFuncp2
                    = SmtUtil::getCreateConstraintSetupFunc(classp, m_memberMap);
                randomizeFuncp->addStmtsp((new AstTaskRef{fl, constrSetupFuncp2})->makeStmt());
                randomizeFuncp->addStmtsp(
                    new AstAssign{fl, new AstVarRef{fl, localGenp, VAccess::WRITE},
                                  new AstVarRef{fl, VN_AS(classGenp->user2p(), NodeModule),
                                                classGenp, VAccess::READ}});
            }

            // Refresh array element tables after resize, on localGenp -- AFTER the
            // classGenp copy above, so this overwrites whatever (possibly now-stale,
            // pre-resize) entry that copy brought in. write_var's compile-time,
            // once-ever registration (AstVar::user3()) does not re-run on the second
            // lowering pass below, so it is redone here by hand, same as the
            // class-level pattern above.
            for (AstVar* const arrVarp : allSizeArrays) {
                // The size var itself needs write_var'ing here too, unconditionally:
                // the pin below always references it by name, but nothing else in
                // THIS with-block's own (re-)lowered tree is guaranteed to touch it --
                // unlike the class-level pattern, where the class's constraint setup
                // always re-asserts the arr.size() == expr equality (and so always
                // write_vars the size var as a side effect), a with-block that adds
                // unique{} to an array sized by a *different* call/constraint has no
                // size-var reference of its own to trigger that.
                if (AstVar* const sizeVarp = VN_CAST(arrVarp->user4p(), Var)) {
                    AstCMethodHard* const sizeMethodp
                        = new AstCMethodHard{fl, new AstVarRef{fl, localGenp, VAccess::READWRITE},
                                             VCMethod::RANDOMIZER_WRITE_VAR};
                    sizeMethodp->dtypeSetVoid();
                    AstNodeModule* const sizeClassp = VN_AS(sizeVarp->user2p(), NodeModule);
                    AstVarRef* const sizeVarRefp
                        = new AstVarRef{fl, sizeClassp, sizeVarp, VAccess::WRITE};
                    sizeVarRefp->classOrPackagep(sizeClassp);
                    sizeMethodp->addPinsp(sizeVarRefp);
                    sizeMethodp->addPinsp(new AstConst{fl, AstConst::Unsized64{},
                                                       static_cast<uint64_t>(sizeVarp->width())});
                    AstNodeExpr* const sizeNamep = new AstCExpr{
                        fl, AstCExpr::Pure{}, "\"" + sizeVarp->name() + "\"", sizeVarp->width()};
                    sizeMethodp->addPinsp(sizeNamep);
                    sizeMethodp->addPinsp(new AstConst{fl, AstConst::Unsized64{}, 0});
                    randomizeFuncp->addStmtsp(sizeMethodp->makeStmt());
                }

                if (isDynArrOfClassTypeRecurse(arrVarp->dtypep())) {
                    const uint32_t unpackedDims = arrVarp->dtypep()->dimensions(false).second;
                    if (unpackedDims > 1) {
                        // A genuinely nested (unpackedDims > 1) dynamic array of
                        // class-typed elements already hits unrelated, pre-existing
                        // unsupported-constraint/internal-error paths well before
                        // reaching a randomize() with {} two-phase solve, so this
                        // can't currently be exercised from here.
                        arrVarp->v3warn(  // LCOV_EXCL_LINE
                            E_UNSUPPORTED,
                            "Unsupported: Nested array element access in global constraint");
                    }
                    continue;
                }
                AstCMethodHard* const methodp
                    = new AstCMethodHard{fl, new AstVarRef{fl, localGenp, VAccess::READWRITE},
                                         VCMethod::RANDOMIZER_WRITE_VAR};
                methodp->dtypeSetVoid();

                AstNodeModule* const arrClassp = VN_AS(arrVarp->user2p(), NodeModule);
                AstVarRef* const varRefp = new AstVarRef{fl, arrClassp, arrVarp, VAccess::WRITE};
                varRefp->classOrPackagep(arrClassp);
                methodp->addPinsp(varRefp);

                const uint32_t dimension = arrVarp->dtypep()->dimensions(false).second;

                const size_t width = SmtUtil::arrayElementDTypep(arrVarp->dtypep())->width();
                methodp->addPinsp(new AstConst{fl, AstConst::Unsized64{}, width});
                AstNodeExpr* const varnamep = new AstCExpr{
                    fl, AstCExpr::Pure{}, "\"" + SmtUtil::varName(arrVarp->name()) + "\"",
                    arrVarp->width()};
                varnamep->dtypep(arrVarp->dtypep());
                methodp->addPinsp(varnamep);
                methodp->addPinsp(new AstConst{fl, AstConst::Unsized64{}, dimension});

                randomizeFuncp->addStmtsp(methodp->makeStmt());
            }

            expandUniqueElementList(capturedClonep->declsp());
            AstBegin* const elementSetupBlockp
                = new AstBegin{fl, "__Vsetup_constraints", capturedClonep, true};
            randomizeFuncp->addStmtsp(elementSetupBlockp);
            ConstraintExprVisitor{classp,
                                  m_memberMap,
                                  capturedClonep->declsp(),
                                  elementSetupBlockp,
                                  localGenp,
                                  randModeVarp,
                                  m_writtenVars,
                                  m_softVarIds,
                                  m_sizedVarps,
                                  m_withSolvedVars,
                                  &m_uniqueConstraintId,
                                  m_uniqueNames,
                                  m_modeVars,
                                  nullptr};
            SmtUtil::replaceWithLowered(capturedClonep);

            // Pin the sizes so the final solve can't move them
            for (AstVar* const arrVarp : allSizeArrays) {
                randomizeFuncp->addStmtsp(newPinSizeVariable(fl, arrVarp, localGenp));
            }
            addRetryPins(fl, randomizeFuncp, localGenp, sizeOkVarp, retry, allSizeArrays);
            randomizeFuncp->addStmtsp(repinsp);

            // Final solve: element values with sizes pinned
            AstCExpr* const solverCall2p = newSolverCallp(localGenp);
            randomizeFuncp->addStmtsp(
                new AstAssign{fl, new AstVarRef{fl, finalOkVarp, VAccess::WRITE}, solverCall2p});
            addRetryRestore(fl, randomizeFuncp, sizeOkVarp, finalOkVarp, retry);
            if (finalKeepsp) {
                AstNodeExpr* condp = new AstAnd{fl, new AstVarRef{fl, sizeOkVarp, VAccess::READ},
                                                new AstVarRef{fl, finalOkVarp, VAccess::READ}};
                if (retry.retryVarp) {
                    condp = new AstAnd{
                        fl, condp,
                        new AstLogNot{fl, new AstVarRef{fl, retry.retryVarp, VAccess::READ}}};
                }
                randomizeFuncp->addStmtsp(new AstIf{fl, condp, finalKeepsp});
            }

            randomizeFuncp->addStmtsp(new AstAssign{
                fl, new AstVarRef{fl, retVarp, VAccess::WRITE},
                new AstAnd{fl,
                           new AstAnd{fl, new AstVarRef{fl, basicOkVarp, VAccess::READ},
                                      new AstVarRef{fl, sizeOkVarp, VAccess::READ}},
                           new AstVarRef{fl, finalOkVarp, VAccess::READ}}});
        } else {
            VL_DO_DANGLING(capturedClonep->deleteTree(), capturedClonep);
            AstNodeStmt* repinsp = nullptr;  // No second solve to pin or keep sizes for
            AstNodeStmt* finalKeepsp = nullptr;
            AstNodeStmt* const keepsp
                = addSizePins(fl, classp, randomizeFuncp, localGenp, randModeVarp, allSizeArrays,
                              withSizeArrays, withGuardVarps, repinsp, finalKeepsp);
            resizeStmtsp = AstNode::addNextNull(keepsp, resizeStmtsp);

            // Call the solver and set return value
            AstCExpr* const solverCallp = newSolverCallp(localGenp);
            randomizeFuncp->addStmtsp(
                new AstAssign{fl, new AstVarRef{fl, retVarp, VAccess::WRITE},
                              new AstAnd{fl, basicRandomizeFuncCallp, solverCallp}});

            // Resize constrained arrays only when solver succeeds
            if (resizeStmtsp) {
                AstIf* const ifp
                    = new AstIf{fl, new AstVarRef{fl, retVarp, VAccess::READ}, resizeStmtsp};
                randomizeFuncp->addStmtsp(ifp);
            }
        }
    }
    AstNodeExpr* lowerStdRandomizeWith(AstNodeFTaskRef* nodep, AstFunc* randomizeFuncp,
                                       AstNode* capturedTreep, AstVar* stdrandp) override {
        FileLine* const fl = nodep->fileline();
        // Clear old constraints and variables for std::randomize with clause
        randomizeFuncp->addStmtsp(
            implementConstraintsClearAll(randomizeFuncp->fileline(), stdrandp));
        AstBegin* const holderp = SmtUtil::newItemsHolderp(fl, capturedTreep);
        // IEEE 1800-2023 18.4: a size-constrained array is resized, then its elements are
        // randomized; solved this way when a hard size equality fails at the current size
        const StdRandomizeIndexBoundsVisitor bounds{holderp->declsp()};
        std::vector<const AstConstraintExpr*> fixedps;
        if (bounds.inBounds() && bounds.pure()) {
            for (const AstNode* const itemp : VNList<AstNode>{holderp->declsp()}) {
                const AstConstraintExpr* const cexprp = VN_CAST(itemp, ConstraintExpr);
                if (cexprp && fixedStdArgVarp(cexprp)) fixedps.push_back(cexprp);
            }
        }
        AstVar* okVarp = nullptr;
        if (!fixedps.empty())
            okVarp = addStdResizeSolve(fl, randomizeFuncp, holderp, bounds, fixedps, stdrandp);
        AstBegin* const setupBlockp = new AstBegin{fl, "__Vsetup_constraints", nullptr, true};
        lowerStdConstraints(setupBlockp, holderp, stdrandp);
        if (!okVarp) {
            randomizeFuncp->addStmtsp(setupBlockp);
            return newStdSolverCallp(fl, stdrandp);
        }
        AstIf* const masterp
            = new AstIf{fl, new AstLogNot{fl, new AstVarRef{fl, okVarp, VAccess::READ}},
                        implementConstraintsClearAll(fl, stdrandp)};
        masterp->addThensp(setupBlockp);
        masterp->addThensp(new AstAssign{fl, new AstVarRef{fl, okVarp, VAccess::WRITE},
                                         newStdSolverCallp(fl, stdrandp)});
        randomizeFuncp->addStmtsp(masterp);
        return new AstVarRef{fl, okVarp, VAccess::READ};
    }
    // When a fixed size does not hold at the current size, solve the sizes, resize, and solve
    // the elements, without reporting unsatisfied constraints; on failure the arrays are put
    // back and the usual solve follows
    AstVar* addStdResizeSolve(FileLine* fl, AstFunc* randomizeFuncp, AstBegin* holderp,
                              const StdRandomizeIndexBoundsVisitor& bounds,
                              const std::vector<const AstConstraintExpr*>& fixedps,
                              AstVar* stdrandp) {
        AstVar* const okVarp = new AstVar{fl, VVarType::BLOCKTEMP, "__Vsize_ok",
                                          randomizeFuncp->findBasicDType(VBasicDTypeKwd::BIT)};
        okVarp->funcLocal(true);
        randomizeFuncp->addDeclsp(okVarp);
        randomizeFuncp->addStmtsp(new AstAssign{fl, new AstVarRef{fl, okVarp, VAccess::WRITE},
                                                new AstConst{fl, AstConst::BitFalse{}}});
        AstBegin* const sizeHolderp = holderp->cloneTree(false);
        AstNodeExpr* mismatchp = nullptr;
        AstNodeStmt* saveStmtsp = nullptr;
        AstNodeStmt* restoreStmtsp = nullptr;
        AstNodeStmt* resizeStmtsp = nullptr;
        for (const AstConstraintExpr* const itemp : fixedps) {
            AstVar* const arrVarp = fixedStdArgVarp(itemp);
            AstNodeExpr* const neqp = new AstLogNot{fl, itemp->exprp()->cloneTree(false)};
            mismatchp = mismatchp ? new AstLogOr{fl, mismatchp, neqp} : neqp;
            if (arrVarp->user4p()) continue;
            AstVar* const sizeVarp = new AstVar{
                fl, VVarType::BLOCKTEMP, SmtUtil::sizeVarName(arrVarp), itemp->findIntDType()};
            sizeVarp->funcLocal(true);
            randomizeFuncp->addDeclsp(sizeVarp);
            arrVarp->user4p(sizeVarp);
            sizeHolderp->addDeclsp(createSizeGteZeroConstraint(fl, sizeVarp));
            if (const int sizeLimit = queueSizeLimit(arrVarp)) {
                AstVarRef* const sizeRefp = new AstVarRef{fl, sizeVarp, VAccess::READ};
                sizeRefp->user1(true);
                AstLteS* const maxp = new AstLteS{
                    fl, sizeRefp, new AstConst{fl, static_cast<uint32_t>(sizeLimit)}};
                maxp->user1(true);
                sizeHolderp->addDeclsp(new AstConstraintExpr{fl, maxp});
            }
            AstVar* const savedVarp = new AstVar{
                fl, VVarType::BLOCKTEMP, "__V" + arrVarp->name() + "_saved", arrVarp->dtypep()};
            savedVarp->funcLocal(true);
            randomizeFuncp->addDeclsp(savedVarp);
            saveStmtsp = AstNode::addNext(
                saveStmtsp, static_cast<AstNodeStmt*>(
                                new AstAssign{fl, new AstVarRef{fl, savedVarp, VAccess::WRITE},
                                              new AstVarRef{fl, arrVarp, VAccess::READ}}));
            restoreStmtsp = AstNode::addNext(
                restoreStmtsp, static_cast<AstNodeStmt*>(
                                   new AstAssign{fl, new AstVarRef{fl, arrVarp, VAccess::WRITE},
                                                 new AstVarRef{fl, savedVarp, VAccess::READ}}));
            AstCMethodHard* const resizep = new AstCMethodHard{
                fl, new AstVarRef{fl, arrVarp, VAccess::WRITE}, VCMethod::DYN_RESIZE,
                new AstVarRef{fl, sizeVarp, VAccess::READ}};
            resizep->dtypeSetVoid();
            AstCMethodHard* const basicp
                = new AstCMethodHard{fl, new AstVarRef{fl, stdrandp, VAccess::READWRITE},
                                     VCMethod::RANDOMIZER_BASIC_STD_RANDOMIZATION,
                                     new AstVarRef{fl, arrVarp, VAccess::READWRITE}};
            basicp->addPinsp(
                new AstConst{fl, AstConst::Unsized64{}, static_cast<uint64_t>(arrVarp->width())});
            basicp->dtypeSetVoid();
            resizeStmtsp = AstNode::addNext(resizeStmtsp, resizep->makeStmt());
            resizeStmtsp = AstNode::addNext(resizeStmtsp, basicp->makeStmt());
        }
        StdRandomizeSizeVarVisitor{sizeHolderp};
        AstIf* const retryp = new AstIf{fl, mismatchp, newQuietUnsatp(fl, stdrandp, true)};
        retryp->addThensp(saveStmtsp);
        addStdSolve(retryp, sizeHolderp, stdrandp, okVarp);
        AstIf* const resizeIfp
            = new AstIf{fl, new AstVarRef{fl, okVarp, VAccess::READ}, resizeStmtsp};
        retryp->addThensp(resizeIfp);
        resizeIfp->addThensp(
            new AstAssign{fl, new AstVarRef{fl, okVarp, VAccess::WRITE}, bounds.newInBoundsp(fl)});
        AstIf* const elemIfp = new AstIf{fl, new AstVarRef{fl, okVarp, VAccess::READ}};
        resizeIfp->addThensp(elemIfp);
        addStdSolve(elemIfp, holderp->cloneTree(false), stdrandp, okVarp);
        retryp->addThensp(newQuietUnsatp(fl, stdrandp, false));
        retryp->addThensp(new AstIf{
            fl, new AstLogNot{fl, new AstVarRef{fl, okVarp, VAccess::READ}}, restoreStmtsp});
        randomizeFuncp->addStmtsp(retryp);
        return okVarp;
    }
    static AstNodeStmt* newQuietUnsatp(FileLine* fl, AstVar* stdrandp, bool quiet) {
        AstCMethodHard* const callp = new AstCMethodHard{
            fl, new AstVarRef{fl, stdrandp, VAccess::READWRITE}, VCMethod::RANDOMIZER_QUIET_UNSAT,
            new AstConst{fl, AstConst::BitTrue{}, quiet}};
        callp->dtypeSetVoid();
        return callp->makeStmt();
    }
    // Element limit of a bounded queue, zero when unbounded (IEEE 1800-2023 7.10.5)
    static int queueSizeLimit(const AstVar* varp) {
        const AstQueueDType* const queueDtp = VN_CAST(varp->dtypep()->skipRefp(), QueueDType);
        if (!queueDtp || !queueDtp->boundp()) return 0;
        AstNodeExpr* boundp = V3Const::constifyEdit(queueDtp->boundp()->cloneTree(false));
        const int limit = VN_AS(boundp, Const)->toSInt() + 1;
        VL_DO_DANGLING(boundp->deleteTree(), boundp);
        return limit;
    }
    // Argument whose size a hard equality fixes outside the solve
    static AstVar* fixedStdArgVarp(const AstConstraintExpr* cexprp) {
        const AstEq* const eqp = cexprp->isSoft() ? nullptr : VN_CAST(cexprp->exprp(), Eq);
        if (!eqp) return nullptr;
        const AstCMethodHard* methodp = VN_CAST(eqp->lhsp(), CMethodHard);
        const AstNodeExpr* valuep = eqp->rhsp();
        if (!methodp) {
            methodp = VN_CAST(eqp->rhsp(), CMethodHard);
            valuep = eqp->lhsp();
        }
        if (!methodp || methodp->method() != VCMethod::DYN_SIZE || valuep->user1()) return nullptr;
        const AstVarRef* const refp = VN_CAST(methodp->fromp(), VarRef);
        if (!refp || !refp->varp()->isStdRandomizeArg()) return nullptr;
        // Elements are refilled by basic randomization, which keeps only integral values in
        // their domain (not enum or struct values)
        const AstNodeDType* elemDtp = refp->varp()->dtypep()->skipRefToEnump();
        while (elemDtp->isNonPackedArray()) elemDtp = elemDtp->subDTypep()->skipRefToEnump();
        const AstBasicDType* const basicp = VN_CAST(elemDtp, BasicDType);
        return basicp && basicp->isIntegralOrPacked() ? refp->varp() : nullptr;
    }
    // Solve the with-clause constraints again under the given if
    void addStdSolve(AstIf* ifp, AstBegin* holderp, AstVar* stdrandp, AstVar* okVarp) {
        FileLine* const fl = holderp->fileline();
        ifp->addThensp(implementConstraintsClearAll(fl, stdrandp));
        AstBegin* const setupBlockp = new AstBegin{fl, "__Vsetup_constraints", nullptr, true};
        ifp->addThensp(setupBlockp);
        lowerStdConstraints(setupBlockp, holderp, stdrandp);
        ifp->addThensp(new AstAssign{fl, new AstVarRef{fl, okVarp, VAccess::WRITE},
                                     newStdSolverCallp(fl, stdrandp)});
    }
    static AstCExpr* newStdSolverCallp(FileLine* fl, AstVar* stdrandp) {
        AstCExpr* const solverCallp = new AstCExpr{fl};
        solverCallp->dtypeSetBit();
        solverCallp->add(new AstVarRef{fl, stdrandp, VAccess::READWRITE});
        solverCallp->add(".next()");
        return solverCallp;
    }
    void lowerStdConstraints(AstBegin* setupBlockp, AstBegin* holderp, AstVar* stdrandp) {
        setupBlockp->addStmtsp(holderp);
        expandUniqueElementList(holderp->declsp());
        ConstraintExprVisitor{nullptr,      m_memberMap,      holderp->declsp(),     setupBlockp,
                              stdrandp,     nullptr,          m_writtenVars,         m_softVarIds,
                              m_sizedVarps, m_withSolvedVars, &m_uniqueConstraintId, m_uniqueNames,
                              m_modeVars,   nullptr};
        SmtUtil::replaceWithLowered(holderp);
    }
    AstNodeExpr* lowerCheckOnly(AstClass* classp, AstFunc* funcp) override {
        FileLine* const fl = classp->fileline();
        AstVar* const classGenp = SmtUtil::getRandomGenerator(classp);
        if (!classGenp) return new AstConst{fl, AstConst::WidthedValue{}, 32, 1};
        AstNodeModule* const genModp = VN_AS(classGenp->user2p(), NodeModule);
        funcp->addStmtsp(implementConstraintsClear(fl, classGenp));
        AstTask* const setupAllTaskp = SmtUtil::getCreateConstraintSetupFunc(classp, m_memberMap);
        funcp->addStmtsp((new AstTaskRef{fl, setupAllTaskp})->makeStmt());
        AstCExpr* const solverCallp = new AstCExpr{fl};
        solverCallp->dtypeSetBit();
        solverCallp->add(new AstVarRef{fl, genModp, classGenp, VAccess::READWRITE});
        solverCallp->add(".next_check_only(__Vm_rng)");
        classp->needRNG(true);
        return solverCallp;
    }
};

//######################################################################
// V3SolverSmt class functions

std::unique_ptr<V3SolverLowering> V3SolverSmt::newLowering(VMemberMap& memberMap,
                                                           V3UniqueNames& uniqueNames,
                                                           const RandModeVars& modeVars,
                                                           VNDeleter& deleter) const {
    return std::unique_ptr<V3SolverLowering>{
        new SolverSmtLowering{memberMap, uniqueNames, modeVars, deleter}};
}

std::vector<std::string> V3SolverSmt::runtimeCFlags() const {
    std::vector<std::string> cflags;
    const std::string solver = V3Options::getenvVERILATOR_SOLVER();
    if (solver != "") {
        cflags.emplace_back("-DVM_SOLVER_DEFAULT='\"" + V3OutFormatter::quoteNameControls(solver)
                            + "\"'");
    }
    const std::string sampler = V3Options::getenvVERILATOR_RAND_SAMPLER();
    if (sampler != "") {
        cflags.emplace_back("-DVM_RAND_SAMPLER_DEFAULT='\""
                            + V3OutFormatter::quoteNameControls(sampler) + "\"'");
    }
    return cflags;
}
