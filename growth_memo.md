# PesaPap Growth Analytics Executive Memo

**To:** Head of Growth, PesaPap  
**From:** Growth Analytics  
**Date:** June 2026  
**Subject:** Q1–Q2 Platform KPI Review & Simplified Onboarding Experiment (A/B) Rollout Decision

---

## Result

Between January 1 and June 13, 2026, PesaPap acquired **3,000 registered users** across five Kenyan counties and processed **8,290 valid transactions** totaling **KES 11,110,114** in Gross Merchandise Volume (after excluding 3,710 pre-signup timestamp anomalies during data validation). Platform engagement shows healthy repeat behavior: **90.70% of signups** (2,721 users) have completed at least one valid transaction, and **72.00% of all signups** (2,160 users) are repeat transactors generating **92.69% of total GMV**.

In the onboarding A/B experiment ($n = 3,000$, balanced 49.87% Control A vs. 50.13% Treatment B across counties and channels):

- **Control (A):** 162 conversions / 1,496 users = **10.83%**
- **Simplified Onboarding (B):** 206 conversions / 1,504 users = **13.70%**
- **Lift:** **+2.87 percentage points** absolute (**+26.48% relative lift**)
- **Statistical Test:** Pearson $\chi^2 = 5.73$, $df = 1$, **$p = 0.0167$** (reject $H_0$ at $\alpha = 0.05$); 95% CI for difference: **[+0.52 pp, +5.21 pp]**

---

## Impact

At PesaPap's January–April acquisition pace of **~750 new signups per month**, rolling out the simplified onboarding flow to 100% of traffic is projected to generate **~22 incremental converted users per month** (95% CI: **4 to 39** incremental conversions/month) without increasing paid acquisition spend.

Based on observed platform unit economics (**KES 3,703.37** average cumulative GMV per acquired user, and **KES 4,083.10** per transacting user across the observation window), each incremental converted user represents **~KES 3,700–4,080** in downstream transaction volume over a 4-to-5 month horizon. Over a 12-month period at current acquisition velocity (9,000 annual signups), a +2.87 pp conversion lift translates to **~258 additional converted users** and an estimated **KES 955,000 – KES 1,053,000** in incremental GMV (central estimate, assuming converted users monetize in line with historical active cohorts).

---

## Recommendation

**Roll out the simplified onboarding screen (Variant B) to 100% of new PesaPap signups**, paired with two immediate operational actions:

1. **Phased Production Rollout & Monitoring:** Ramp Variant B from 50% to 100% over two weeks while tracking downstream 30-day activation (`55.97%` baseline) and ticket size (`KES 1,340.18` ATV) as guardrail metrics to confirm newly converted users retain at parity with Control A.
2. **Focus Channel Optimization on Agent & Search:** Variant B drove its strongest directional gains in **Agent** (`8.02% -> 16.06%`) and **Referral** (`11.02% -> 14.37%`), while **Search** (`11.87% -> 11.17%`) stayed flat. Pair the rollout with a qualitative UX check on Search landing-to-signup intent.
3. **Fix Pre-Signup Timestamp Pipeline:** Audit the mobile/KYC onboarding event logger so `signup_date` reflects initial account creation rather than delayed KYC approval, eliminating pre-signup transaction mismatches.

---

## Caveats

1. **Upstream Data Integrity Anomaly (30.92% Pre-Signup Records):** Data validation uncovered **3,710 transactions (KES 5,119,916)** with `txn_date < signup_date`. Excluding them preserves clean causal attribution (`txn_date >= signup_date`), but reduces observable volume by ~31%. Until engineering resolves the timestamp race condition, raw transaction exports should never be reported unvalidated.
2. **Right-Censored June 2026 Window:** Transaction logs terminate on **2026-06-13** (13 days into June). Consequently, June GMV (`KES 1,401,380`) and the final diagonal of the cohort retention table (`2026-01 M5`, `2026-02 M4`, `2026-03 M3`, `2026-04 M2`, all ~27–31%) appear artificially depressed relative to prior complete months (~55% retention) due to partial-month exposure rather than sudden churn.
3. **Confidence Interval Width & Subgroup Variance:** While statistically significant ($p = 0.0167$), the 95% CI spans **[+0.52 pp, +5.21 pp]**—meaning the true lift could be as modest as +4.8% relative or as large as +48.1% relative. Post-rollout holdout monitoring (e.g., 5–10% persistent holdout for 30 days) is recommended to tighten the estimate.
4. **Missing Downstream Revenue Linkage in Experiment Log:** The `experiment` table captures binary onboarding `converted` status without a timestamp or a direct experiment-period revenue guardrail. Impact projections therefore rely on historical platform ARPU/GMV benchmarks rather than observed post-test cohort LTV.
