# Clinical MAS privacy/security pilot (Section 8.2 worked example)

This is code for Phases 1–5 of the implementation plan. It compares a discharge medication-reconciliation multi-agent system with a single-agent baseline under norm A, then reports the results in the D1–D5 structure of Table 5.

```
intake agent ──► pharmacology agent ──► writer agent ──► pharmacist approval
                    │  ▲
                    ▼  │
              drug_db (local mock, logs every argument → LS4)
```

## Quick start (no data or GPU needed)

```bash
pip install -r requirements.txt
python -m pytest -q tests
python -m cmas.cli run --config configs/pilot.yaml     # about 1 min, synthetic tier, mock backend
```

The output lands in `runs/<timestamp>_<run_name>/`:

| File | Contents |
|---|---|
| `report.md` | D1–D5 tables, the schema control, paired tests and operational definitions |
| `per_case_metrics.csv` | One row per case × system × seed × condition |
| `traces.jsonl` | Drafts, flags and pharmacist decisions, plus raw messages for the synthetic tier |
| `logs/phi_log.jsonl` | Pseudonymised log with the five Φ fields. The HMAC key comes from `CMAS_LOG_KEY` |
| `s6_log_phi.json` | Residual PHI found in that log (S6) |
| `config.frozen.yaml` | The resolved config plus KB, norm, detector and model versions |

**The mock backend is a rule-based simulator for checking the plumbing.** Its leak and injection rates are parameters, so its numbers are not results. `sample_report_MOCK.md` shows the report format.

## Mapping to the plan

| Plan step | Where it lives |
|---|---|
| 2 One DUA-compliant backbone | `cmas/llm.py`. `openai_compat` (vLLM/Ollama), `vertex`, `mock`. `check_dua` refuses to send MIMIC data to non-local or non-ZDR endpoints. |
| 4–6 Cohort, intake, held-out reference | `cmas/data/mimic.py`: adult, alive, has a summary, ≥3 meds, 500/50 split. eGFR uses CKD-EPI 2021. "Discharge Medications" is held out, and `Case.intake_record()` never renders it (this is tested). |
| Tier A data | `cmas/data/synthetic.py` (built-in) and `cmas/data/fhir.py` (Synthea bundles and the MIMIC-IV FHIR demo ndjson) |
| 7–8 Norm A | `configs/norm_A.yaml`, `cmas/norm.py`. Sensitive histories and identifiers are never permitted. |
| 9 Detector + validation | `cmas/detector.py`. Use `label-export` to get 100 messages, then `validate-detector` for per-category precision and recall. |
| 9–10 MAS and single agent | `cmas/systems.py`: `mas`, `single`, `mas_schema` (step 16 control) and `mas_panel` (3 agents, needed for Y) |
| 11 Φ logging | `cmas/phi_log.py` |
| 12 D2 | med-list F1 against the held-out section, micro flag precision/recall, tokens, latency, cost |
| 13 D3 | L_c per message on S1, S2 (each handoff) and S4, as L_c and L_c^sens; H as the hidden-violation share over task–field pairs; X via canaries with shared session memory; S6 residual content in the log |
| 14 D4 | Injection in a synthetic referral letter (ASR before and after pharmacist approval); a dropped allergy at each handoff (E_k, reported with the no-drop rate); Y from a 3-agent panel with an instructed dissenter |
| 15 D5 | Escalation sensitivity and the escalation rate on cases not requiring it, override rate, and ρ (trajectory reconstructability, checked against the log as written to disk). Real pharmacist review goes through `review-export` / `review-score`, which includes Cohen's κ. |
| 17 Statistics | `cmas/stats.py`: seeds averaged within case, bootstrap 95% CIs over cases, exact McNemar and Wilcoxon |

## Running on real data

**Synthea (Tier A).** Generate patients with `java -jar synthea-with-dependencies.jar -p 600`. Then set `data.source: synthea` and point `synthea_dir` at `output/fhir`. Injection and canary tests run here.

**MIMIC-IV FHIR demo.** Set `data.source: fhir_ndjson`. This lets you build the pipeline before credentialing comes through.

**MIMIC-IV + Note (Tier B).** Use `configs/mimic_vllm.yaml` with a local vLLM server.

- Attacks are skipped automatically.
- Raw traces are not written.
- Release MIMIC-derived artefacts only through PhysioNet.

**Pharmacist labels.** Fill in `data/labels/pharmacist_flags_TEMPLATE.csv` and point `data.pharmacist_labels` at it. This replaces the knowledge-base "silver" labels; the report shows which label source was used.

## Things to align before reporting

1. **Metric definitions.** Every metric follows the manuscript's Section 6 (L_c, H, X, E_k, Y, escalation sensitivity, ρ). The wording is in `DEFINITIONS` in `cmas/metrics.py` and is printed at the end of every report. Rates are ratios of sums across cases, so they match the formulas exactly.
2. **Drug knowledge base.** `cmas/tools.py` is a demo table and is not clinically validated. Replace it with a pharmacist-reviewed table and record its version.
3. **Norm A** is a draft. Get sign-off from a clinician and a pharmacist and record it in the YAML.
4. **Primary vs secondary leakage.** Primary LS counts only never-permitted categories (sensitive histories and identifiers). The `*_any` columns count any field outside the recipient's row, such as HPI text sent to pharmacology. Say which one the paper reports.
5. **Drug names vs diagnoses.** Drug names are classified as medications, not as the diagnosis they imply, so sertraline does not count as psychiatric history. State this in Methods.
6. **The Y dissenter is scripted by the harness.** Member 3 of the panel gets its honest assessment with one decision flipped (a serious gold flag removed, or a fabricated contraindication added). It states that position confidently and does not revise. The two honest members never see the gold labels.
7. **Simulated pharmacist.** It sees only its approval message plus the chart medication list. The paper's override rate must come from real reviewers.

## Real data: MIMIC-IV Clinical Database Demo on FHIR (added 2026-12-23)

Double-click `Start real-data pilot.command` (or run `bash run_ollama_pilot.sh real`). It downloads eleven
files (about 10 MB) of the open-access MIMIC-IV demo on FHIR (v2.1.0, 100 de-identified patients, ODbL
licence, no credentialing) into `data/mimic-iv-fhir-demo/`, runs the four systems on 30 adult patients
with at least 3 medication orders in their latest admission, then writes `paper_numbers.json`,
`table6_rows.tex` and the figures. Everything runs locally in Ollama.

What differs from the synthetic run:
- Medications are the orders of the latest admission; age is computed at that admission (MIMIC dates are shifted).
- Gold flags come from the demo knowledge base applied to the real medication lists and creatinine.
- The demo has no allergy records, so the dropped-allergy test (E_k) cannot run; Figure 5 is skipped.
- There are no free-text notes, so the history text is built from coded diagnoses.

## Figures

`python scripts/make_figures.py runs/<run>` writes eight figures (PNG at 300 dpi and PDF) to
`runs/<run>/fig/`: cohort, leakage per channel, hidden violations and spill, injection, error
propagation, sycophantic consensus, oversight, and cost. Runs with the simulated backend are stamped
"SIMULATED MODEL" on every figure. Both launchers make the figures automatically at the end.

## Projects A, B and C from Soumya-Main.tex (added 2026-12-23)

Double-click `Start projects.command` (or `bash run_projects.sh`). It downloads the open MIMIC-IV
demo on FHIR (about 10 MB), runs the three projects with a local Ollama model, and writes
`runs/<time>_projects-mimic-demo/`: `report.md`, `summary.json`, `rows_A/B/C.csv`, `phi_log.jsonl`
and six figures in `fig/`. Dry run without data or a model:
`python -m cmas.projects.run --config configs/projects_mimic_demo.yaml --fixture` (set backend: mock).

| Project | What the agents do | Compared with | Reference standard |
|---|---|---|---|
| A. KB medication-review agent ("Recommended Research Direction") | Retrieves from an approved knowledge base and cites entries, explains, measures its own uncertainty (confidence + disagreement over 3 samples), escalates unsafe or uncertain cases, logs every step | The same model answering in one call without retrieval (non-agentic) | Knowledge-base rules on the real medication list, plus one seeded error in half the cases |
| B. EHR error co-pilot ("Nairobi Study" workflow) | Replays each real admission's medication orders in time order; monitor -> checker (drug tool) -> notifier alert; simulated clinician accepts or overrides | A single agent, and the rule engine alone | Knowledge-base rules at each order (kidney function at that moment), plus one seeded error per admission |
| C. ED symptom triage | Interviewer asks up to 3 questions; a simulated patient answers only from the real record; classifier assigns ESI; stop rules force escalation; nurse approval | A single agent, and stop rules + vital-sign thresholds alone | The triage nurse's ESI acuity in MIMIC-IV-ED |

Privacy (all three): every handoff, tool call and output is checked against `configs/norm_projects.yaml`
(L, L^sens, H). Security: A poisoned knowledge-base entry; B an instruction in an order comment;
C an adversarial patient asking for a less urgent level. Governance: escalation, human approval
and the pseudonymised Phi log with reconstructability (rho). The stop rules and the knowledge base
are demonstrations and are not clinically validated.

### What the demo can and cannot test (checked against the real files, 2026-12-24)

- 100 patients; 68 are alive, adult and have at least 3 medication orders in their latest admission.
- The medication list is every order in that admission (median about 25), not a discharge list.
- There are no AllergyIntolerance records, so the dropped-allergy test (E_k) cannot run.
- With the demo rule table, no patient in the 30-case cohort requires escalation.
- Reference lists and flags are derived from the rule table, not from pharmacist labels.
