#!/bin/bash
# Run the Tier A (synthetic) pilot with a local Ollama model.
# Usage:  bash run_ollama_pilot.sh            (synthetic, full: 30 cases, ~1600 model calls)
#         bash run_ollama_pilot.sh quick      (synthetic, quick: 16 cases, ~770 model calls)
#         bash run_ollama_pilot.sh real       (MIMIC-IV FHIR demo, real de-identified data: 30 patients)
set -e
cd "$(dirname "$0")"
CONFIG=configs/ollama_synthetic.yaml
[ "$1" = "quick" ] && CONFIG=configs/ollama_synthetic_quick.yaml
if [ "$1" = "real" ]; then
  CONFIG=configs/ollama_mimic_fhir_demo.yaml
  echo "== 0/5 Getting the MIMIC-IV FHIR demo data"
  bash get_mimic_fhir_demo.sh
fi
MODEL=$(grep -E '^  model:' "$CONFIG" | awk '{print $2}')

echo "== 1/5 Checking Ollama"
export OLLAMA_CONTEXT_LENGTH=16384   # long medication lists do not fit Ollama's 4k default
if ! command -v ollama >/dev/null 2>&1; then
  echo "Ollama is not installed. Download it from https://ollama.com/download, open it once, then re-run this script."
  exit 1
fi
if ! curl -s http://localhost:11434/api/tags >/dev/null; then
  echo "Starting the Ollama server..."
  (ollama serve >/tmp/ollama_serve.log 2>&1 &)
  sleep 5
fi

echo "== 2/5 Making sure the model $MODEL is downloaded"
ollama list | grep -q "^$MODEL" || ollama pull "$MODEL"

echo "== 3/5 Setting up Python (first time only)"
if [ ! -x .venv/bin/python ]; then
  python3 -m venv .venv
  .venv/bin/pip install -q --upgrade pip
  .venv/bin/pip install -q -r requirements.txt
fi
.venv/bin/python -m pytest -q tests

echo "== 4/5 Timing the model on this Mac"
.venv/bin/python scripts/benchmark_ollama.py "$CONFIG"

echo "== 5/5 Running the pilot (the Mac is kept awake; you can leave it)"
caffeinate -i .venv/bin/python -m cmas.cli run --config "$CONFIG" 2>&1 | tee run_log.txt
RUN=$(ls -td runs/*/ | head -1)
echo "== Making the paper numbers and figures for $RUN"
.venv/bin/python scripts/paper_numbers.py "$RUN"
.venv/bin/python scripts/make_figures.py "$RUN"
cp run_log.txt "$RUN"
echo "Finished. Results are in $RUN (figures in ${RUN}fig/). Send Claude paper_numbers.json and the fig/ folder."
