# Expanded shear-assisted TCT control regime (175)

## Hypothesis and scope
Informed by De Lucca et al., [PRL 137, 205101](https://doi.org/10.1103/rw25-wy15) (2026): near the resistive drift-wave threshold, a shear perturbation might reinforce reduced transport, increasing temperature and strengthening shear. The paper does not establish a TCT actuator pathway. The present ODE is a deliberately uncalibrated hypothesis screen with an assumed saturation and transport closure. Its beta proxy uses the resistive-branch scaling, not the low-density inertial branch or a first-principles GBS implementation.

## Controls
- 4 normalized powers, 3 densities, 2 field-threshold ratios, 3 signs/magnitudes of assumed current-to-shear coupling, feedback on/off, 8 command arms.
- Baseline, exact zero command, heat only, signed shear, signed current, and combined heat/shear/current. All nonzero arms have the same normalized squared-command integral; this is not physical energy equivalence.
- Identical time windows, post-pulse evaluation against same-parameter baselines, feedback ablation, null coupling, RK4 timestep halving.
- Full result table, including negative cases and decision disagreements. No native TCT gate promotion based on ODE outcomes.

## Next physical rung
The worker performs read-only, hash-verified schema inventory of nine retained 166 frames where available; field names alone cannot establish physical shear or transport. Verify potential/velocity conventions, radial metrics, time normalization, density/temperature, stresses, heating and turbulent flux before estimating a physical response. Existing BOUT++ model evolves only psi and vorticity; its electrode runtime equivalence was not established (087 timeout). Do not claim L-H access or run efficacy arms before the relevant runtime/physics prerequisites pass. Native 174 remains storage-blocked; preserve retained data and the 15 GiB guard. No external shot intake or solver modification. No p-B11 extrapolation.

## Local smoke test
1152 parameter cases, 2304 integrations, zero-command and null-coupling error 0, maximum endpoint/tail timestep difference 0.000575095063983122, no screen-decision disagreement. Native inventory was skipped in the local test; it runs on the Ubuntu worker.
