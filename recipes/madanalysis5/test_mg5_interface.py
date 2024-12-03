"""Use MadAnalysis 5 the way MadGraph5_aMC@NLO 3.5.7 does.

cf. is_MA5_compatible_with_this_MG5 in madgraph/various/misc.py and
get_MadAnalysis5_interpreter in madgraph/interface/common_run_interface.py
"""

import logging
import os
import sys

ma5_path = sys.argv[1]

assert os.path.isfile(os.path.join(ma5_path, "bin", "ma5"))

with open(os.path.join(ma5_path, "version.txt")) as version_file:
    version_lines = [
        line for line in version_file if line.startswith("MA5 version :")
    ]
assert len(version_lines) == 1, version_lines
version = tuple(int(x) for x in version_lines[0].split(":")[1].strip().split("."))
assert version >= (1, 6, 32), version

sys.path.insert(0, ma5_path)
from madanalysis.interpreter.ma5_interpreter import MA5Interpreter  # noqa: E402

interpreter = MA5Interpreter(
    ma5_path,
    LoggerLevel=logging.INFO,
    LoggerStream=sys.stdout,
    forced=True,
    no_compilation=False,
)
archi_info = interpreter.main.archi_info
assert archi_info.has_root
assert archi_info.has_fastjet
assert archi_info.has_zlib
interpreter.init_parton()
