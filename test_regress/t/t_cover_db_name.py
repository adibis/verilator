#!/usr/bin/env python3
# DESCRIPTION: Verilator: Verilog Test driver/expect definition
#
# This program is free software; you can redistribute it and/or modify it
# under the terms of either the GNU Lesser General Public License Version 3
# or the Perl Artistic License Version 2.0.
# SPDX-FileCopyrightText: 2026 Wilson Snyder
# SPDX-License-Identifier: LGPL-3.0-only OR Artistic-2.0

import vltest_bootstrap

test.scenarios('vlt')

test.compile(verilator_flags2=['--binary', '--coverage'],
             v_flags2=['\'+define+DB_NAME=\"' + test.obj_dir + '/named.dat\"\''])

test.execute(all_run_flags=["+verilator+coverage+file+" + test.coverage_filename])

# The name the design gives, not the plusarg's, which it overrides
test.file_grep(test.obj_dir + "/named.dat", r"t\.cg\.cp\.one' 1")
if os.path.exists(test.coverage_filename):
    test.error("Unexpected coverage file " + test.coverage_filename)

test.passes()
