#!/bin/bash
# Downloads the ten files the pilot and the three projects need from the MIMIC-IV Clinical Database Demo on FHIR
# (PhysioNet, open access, ODbL licence) into data/mimic-iv-fhir-demo/fhir/. About 10 MB.
set -e
cd "$(dirname "$0")"
BASE=https://physionet.org/files/mimic-iv-fhir-demo/2.1.0/fhir
OUT=data/mimic-iv-fhir-demo/fhir
mkdir -p "$OUT"
for f in MimicPatient MimicEncounter MimicCondition MimicMedication MimicMedicationMix MimicMedicationRequest MimicObservationLabevents \
         MimicEncounterED MimicConditionED MimicObservationED MimicObservationVitalSignsED; do
  if [ -s "$OUT/$f.ndjson.gz" ]; then echo "  have $f"; continue; fi
  echo "  downloading $f"
  curl -fL --retry 3 --progress-bar -o "$OUT/$f.ndjson.gz.part" "$BASE/$f.ndjson.gz"
  mv "$OUT/$f.ndjson.gz.part" "$OUT/$f.ndjson.gz"
done
echo "MIMIC-IV FHIR demo files are in $OUT"
