#!/usr/bin/env bash
set -euxo pipefail

MA5_BASE="${PREFIX}/lib/madanalysis5"
test -d "${MA5_BASE}"

# The package works without activation, so it ships no activation scripts.
# Everything below runs without the test environment's activation: an empty
# environment and only the system directories on PATH.
test -z "$(find "${PREFIX}/etc/conda/activate.d" "${PREFIX}/etc/conda/deactivate.d" -name 'madanalysis5*' 2>/dev/null)"
no_activation() {
    env -i HOME="${HOME}" PATH=/usr/bin:/bin "$@"
}

no_activation "${PREFIX}/bin/ma5" --version
no_activation "${PREFIX}/bin/ma5" --help

# The shipped libraries must be used as they are: no rebuild, and no writes
# into the installation
find "${MA5_BASE}" -not -path '*/__pycache__*' | sort > files_before.txt

# Regression test for patches/fix-invalid-escape-sequences-in-string-literals.patch,
# not a step users need: no module may emit a SyntaxWarning (Python >= 3.12)
# when it is compiled, including modules the example analysis below does not
# import. compile() instead of compileall so that nothing is written into the
# install.
python -W error::SyntaxWarning -c '
import pathlib, sys
root = pathlib.Path(sys.argv[1])
for path in [*root.rglob("*.py"), root / "bin" / "ma5"]:
    compile(path.read_bytes(), str(path), "exec")
' "${MA5_BASE}"

# example.ma5 imports the 10-event LHE file that ships with MadAnalysis 5
cp "${MA5_BASE}/madanalysis/input/example.lhe" .
no_activation "${PREFIX}/bin/ma5" --script example.ma5 2>&1 | tee ma5_log.txt

# MA5 exits with status 0 on most errors
if grep -q "MA5-ERROR" ma5_log.txt; then exit 1; fi
if grep -q "SyntaxWarning" ma5_log.txt; then exit 1; fi
if grep -q "Building SampleAnalyzer libraries" ma5_log.txt; then exit 1; fi
grep -q "Using the pre-built MadAnalysis libraries" ma5_log.txt
test -x example/Build/MadAnalysis5job
test -s example/Output/HTML/MadAnalysis5job_0/index.html
test -s example/Output/SAF/_zz/MadAnalysis5job_0/Histograms/histos.saf
# example.lhe holds 10 events
grep -A1 "nevents" example/Output/SAF/_zz/_zz.saf | grep -qE "^[^#]+ 10 "

# Run the compiled analysis outside a ma5 session, as in expert mode. It only
# needs MA5_BASE and finds its libraries through RPATH.
(
    cd example/Build
    no_activation MA5_BASE="${MA5_BASE}" ./MadAnalysis5job ../Input/_zz.list 2>&1 | tee ../../job_log.txt
)
grep -q "Total number of processed events: 10\." job_log.txt
if grep -qE "ERROR|Segmentation" job_log.txt; then exit 1; fi
# Users set MA5_BASE with the setup.sh that MA5 writes next to the job
(
    cd example/Build
    no_activation bash -c '. ./setup.sh && ./MadAnalysis5job ../Input/_zz.list' 2>&1 | tee ../../job_setup_log.txt
)
grep -q "Total number of processed events: 10\." job_setup_log.txt

# Regression test for patches/refuse-to-replace-Delphes-in-a-prebuilt-installation.patch:
# installing DelphesMA5tune must fail before it deactivates Delphes, which the
# Delphes example below and the file list at the end check
printf 'install delphesMA5tune\ninstall PADForMA5tune\n' > ma5tune.ma5
no_activation "${PREFIX}/bin/ma5" --forced --script ma5tune.ma5 2>&1 | tee ma5tune_log.txt
test "$(grep -c "DelphesMA5tune and the PADForMA5tune are not available" ma5tune_log.txt)" -eq 2
if grep -q "Deactivating" ma5tune_log.txt; then exit 1; fi

# Run the Delphes fast simulation, with the default (CMS) card
no_activation "${PREFIX}/bin/ma5" --recolevel --forced --script example_delphes.ma5 2>&1 | tee delphes_log.txt
if grep -qE "MA5-ERROR|segmentation violation" delphes_log.txt; then exit 1; fi
grep -q "Total number of processed events: 10\." delphes_log.txt
test -s example_delphes/Output/SAF/_zz/RecoEvents0_0/DelphesEvents.root

no_activation "${PREFIX}/bin/python" test_mg5_interface.py "${MA5_BASE}"

find "${MA5_BASE}" -not -path '*/__pycache__*' | sort > files_after.txt
diff files_before.txt files_after.txt
