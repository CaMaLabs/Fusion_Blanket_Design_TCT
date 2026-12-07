# TCT steered-orbit current-sheet replay

This experiment replays short sections of computed DIII-D probe trajectories in the normalized local resistive MHD model. The comparison tests the mechanical effect of the modeled motion on current-sheet width and peak sampled current.

## Results

All four flybys fell short of the width and peak-current criteria at all 49 sampled times after accounting for mesh and time-step sensitivity. Requiring only 27 common width stations gave zero passing samples as well. The one coarse pass occurred at normalized time 0.0375 in the farther flyby. Its nominal half-maximum width gain went from +0.2531% on the coarse run to +0.0386% on the first fine run and +0.0075% at the smallest step, below the +0.020% width threshold. The median central-half-current width change at that instant was −0.0052% on the finest run.

| Replay | Robust passing frames | Minimum peak-current increase at or after the kick, finest run |
| --- | ---: | ---: |
| Forward near | 0/49 | +528.3% |
| Reverse near | 0/49 | +529.7% |
| Forward far | 0/49 | +349.5% |
| Forward larger scale | 0/49 | +536.8% |

The vector-velocity implementation reproduced the archived brake-and-hold widths and peaks exactly at all 49 coarse sampling times.

## Next tests

Compare the orbit in the rest frame of the plasma near the sheet. Sweep the assumed local flow if shot-specific rotation is unavailable, and pair each mapped probe trajectory with the corresponding no-probe run. Then test a slower cross-sheet approach and brake within the achievable coil envelope while retaining toroidal motion.

A timescale check under the 0.10 m length mapping puts the archived 2.08 mm approach and brake in about 1.43 ms. The incremental normal acceleration from the modeled I-coils ranges from 1.66 to 3.23 m/s² at the reference orbit across 144 sampled angles, using a linearized force response and assigning all available current to that one direction. With a constant 3.23 m/s² in an ideal coil-only rest-to-rest maneuver, 2.08 mm takes about 51 ms. This estimate excludes ambient force and geometric coupling. A full orbital reachability calculation can incorporate those terms, bandwidth and concurrent steering demands.

## Trajectories and units

The source is the half-mass, fixed-moment probe with angular-momentum and vertical-priority steering, a 5% load increment, and same-area speed-scaled drag. For each direction, the case with the smallest recorded clearance under that load was selected. Those cases were reproduced at 576 steps per lap before exporting traces at 2,304 steps per lap. Both refined orbit trajectories completed three laps. The forward trace launches at 90° and the reverse trace at 270°.

The map unwraps toroidal angle as reference radius times phase displacement. It projects this distance and the radial and vertical offsets onto the local field direction, the outward flux normal, and the third orthogonal axis. The basis comes from DIII-D shot 158103 at 3796 ms evaluated at the reference position. The modeled current sheet is centered at local y = 0. The projected guide and in-plane positions are centered at the kick. The solid's projected displacement normal to the flux surface is added to the assumed stand-off. Hermite interpolation uses orbital position and velocity, with separate intervals on either side of the impulse to preserve the velocity change.

| Replay | Direction | Nominal stand-off | Assumed length unit | Implied sphere radius |
| --- | --- | ---: | ---: | ---: |
| Forward near | Forward | 0.42 | 0.10 m | 23 mm |
| Reverse near | Reverse | 0.42 | 0.10 m | 23 mm |
| Forward far | Forward | 0.55 | 0.10 m | 23 mm |
| Forward larger scale | Forward | 0.42 | 0.20 m | 46 mm |

The patch is approximately 0.21 m long at the 0.10 m scale and lasts approximately 2.45 ms in the orbit trace. The patch length and physical duration double in the larger-scale case. Every case covers normalized time 0 to 0.60, with the kick at 0.30. The length-scale case keeps the approximate normalized transit speed fixed. It changes the physical size represented by the normalization. These calibrations are sensitivity inputs. The physical current-sheet position, local time scale and probe size in DIII-D remain unverified.

## Plasma model and acceptance screen

The local model uses the same periodic double sheet, seeded island, relative velocity penalty, sphere and fluid initial condition as the earlier approach-and-hold replay. It prescribes all three components of the probe velocity. The core magnetic source is set to zero. This isolates kinematic forcing in a local domain. Establishing the trajectory with two-way plasma forces, calibrating normalized MHD parameters, and locating an actual current sheet along the chosen orbit require additional evidence.

The original annular peak-current scan is paired with the no-probe scan at the same time and locations. Each pair excludes points inside the sphere's smooth support. Width uses the original tracked sheet normal and compares common stations. The original screen requires all 36 width stations, mean half-maximum width increase above 0.020%, and peak-current increase at or below 0.100%. The 27-station diagnostic also reports frames that meet the numerical criteria with reduced station coverage. Saved diagnostics include the width containing the central half of positive current as a second width measure.

The coarse calculation uses a 64 × 52 × 52 grid with time step 0.00625. The fine grid uses 96 × 80 × 80. The larger archived time step was unstable for the faster flyby on that grid. The assessment compares the suitable runs with 0.003125 and 0.0015625 fine steps. Its margin combines sensitivity to the three settings and, for width, the manufactured-translation allowance. Spatial resolution and time step both change between the coarse and first fine settings. The resulting margins measure observed sensitivity across these runs.

## Reproduce

Run from the unpacked directory using Python 3, NumPy, SciPy and Matplotlib. The packaged track metadata records the archived and refined orbit inputs. The track exporter can also be copied into the unpacked probe recovery bundle to regenerate the two input files.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 steered_replay.py archive_mesh hold
for level in archive_mesh fine_half_step fine_quarter_step; do
  for case in baseline forward_near reverse_near forward_far forward_large_scale; do
    python3 steered_replay.py "$level" "$case"
  done
done
python3 assess_replay.py --archive input
```

`input/archive_mesh_hold.json` supplies the reference for the hold replay check. The probe recovery bundle contains the orbit code and coil-model inputs.

- [Steering and orbit inputs](https://chatgpt.com/library?file_id=libfile_a784eedf42208191ae687259d5ebb80d&account_id=personal)
- [Original approach-and-hold reference](https://chatgpt.com/library?file_id=libfile_d6bf28a0ef448191bee6078ef42d11d9&account_id=personal)

## Relative-speed and self-field sweep

The follow-on experiment reuses the passing, half-load orbit track and retains the 42 mm commanded stand-off, 23 mm sphere radius, 0.10 m length unit and 4.079 ms time unit. It compares the no-probe baseline, momentum-penalty core, imposed magnetic field, and combination. The field is a divergence-free guide-axis perturbation carried with the core. It uses the archived source geometry, width 0.19 and peak vector-potential coefficient 0.09 in normalized units. Its amplitude stays constant during the nominal pass. The startup sensitivity ramps the core penalty and field over 0.6125 ms. The model assumes the reference fluid is at rest in the sheet-pattern frame. The sweep tests relative-speed sensitivity under that assumption. Independent bulk flow, core heating and absolute magnetic protection remain unresolved.

The probe covers a 0.21 m patch or runs for at most 2.45 ms. The +10 m/s near-comoving case covers 24.5 mm and starts with the core already near the sheet. A transient within this window can depend on how the modeled interaction is initialized. The gate requires all 36 FWHM profiles, strictly above +0.020% widening and at most +0.100% increase in peak sampled plasma current. Refined comparisons deduct the diagnostic, mesh and time-step allowances from the width and add the mesh and time-step allowances to the peak current.

| Sheet and numerical setting | Solid core | Local field only | Core and field |
| --- | ---: | ---: | ---: |
| +10 m/s relative speed, coarse | 1/8 | 0/8 | 1/8 |
| +10 m/s relative speed, refined | 0/8 | 0/8 | 0/8 |
| +10 m/s relative speed, ramped and coarse | 2/8 | 0/8 | 2/8 |
| +10 m/s relative speed, ramped and refined | 0/8 | 0/8 | 0/8 |
| Stationary pattern, coarse and refined | 0/8 | 2/8 | 0/8 |
| −500, −5,000 and −64,683 m/s relative speed, coarse | 0/24 | 0/24 | 0/24 |

The table counts passing post-entry samples against the matched no-probe baseline. At +10 m/s and sudden startup, the solid-only 0.306 ms sample retained 35 of 36 common stations in the refinement. It showed +0.239% adjusted width and +0.074% adjusted peak current on that reduced support. Later samples exceeded the current cap. Ramping both inputs over 0.6125 ms restored full profile coverage at 0.306 ms. The adjusted widening there was +0.0067% for the core and +0.0019% for the combination, below the width threshold.

The stationary-pattern local field alone gave +0.0616% adjusted widening at 1.225 ms and +0.2001% at 2.450 ms. Adjusted peak current increased by +0.00210% and +0.00388%, respectively. The original elliptic and hyperbolic field lines remained trackable at all three topology samples. The qualified samples are isolated in time. Sustained widening, plasmoid breakup and delivery of the prescribed field with physical coils remain unverified.

Results are in the [relative-speed screen](runs/slip_screen.json), [refined comparison](runs/slip_refined.json), [ramped screen](runs/slip_startup_ramp_screen.json) and [refined ramped comparison](runs/slip_startup_ramp_refined.json).

Run from the parent of this directory.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/slip_sweep.py --output plasma/runs/slip_screen.json
python3 plasma/slip_sweep.py --refine --cases near_comoving stationary_pattern --output plasma/runs/slip_refined.json
python3 plasma/slip_sweep.py --cases near_comoving --ramp-s .0006125 --output plasma/runs/slip_startup_ramp_screen.json
python3 plasma/slip_sweep.py --refine --cases near_comoving --ramp-s .0006125 --output plasma/runs/slip_startup_ramp_refined.json
```

Use the same scratch `--cache` path across commands to reuse completed runs for identical inputs.

## Time-resolved field-only sweeps

The field-only follow-up uses the same local MHD model, orbit segment, 42 mm offset, physical units and width/current thresholds. It samples 24 post-entry times across the driven interval, three times the earlier cadence. A ported copy of the original annulus comparison retains the virtual sphere exclusion. The primary field-only comparison keeps all available current profiles and samples the peak over the local disk, including the center. The disk reaches 75 mm in the sheet plane and spans ±40 mm in the nominal normal direction. The peak uses the induced plasma current density in the sampled volume. The width metric remains the mean FWHM of the 36 fixed profile stations. The result also records the number of individual profiles that broaden by more than the mean-width gate.

The screen varies field amplitude by factors of 0.5 and 1.5, tests 40 m/s and 130 m/s relative speeds and reverses the nominal relative direction. It also tests a 0.6125 ms smooth entry and a pulse with 0.30625 ms rise and fall intervals. The latter reaches zero at patch exit and is followed by an unforced continuation. Refined comparisons use the same 64 × 52 × 52 and 80 × 64 × 64 meshes as the prior slip study, with two time steps on the finer mesh. Consecutive passing samples give the observed span and a flag when the final sample still passes.

The drive is a prescribed moving field in a periodic slab. The reference fluid is at rest in the assumed sheet frame and the model holds the earlier calibration assumptions. Field generation by hardware, the actual DIII-D pattern speed and independent bulk flow remain open.

The unmasked nominal case passed at 15 consecutive samples from 1.021 through 2.450 ms, a sampled span of 1.429 ms. Its adjusted width gain at the last sample was +0.2001% and its peak-current increase was +0.00388%. The same refined test at half amplitude passed at 14 consecutive samples and ended with +0.0966% width and +0.00192% peak current. The wider peak-sampling region retained the passes. Under the legacy comparison, the nominal gap between the two passing groups came from incomplete profile coverage under the virtual sphere exclusion.

The shaped pulse reached zero at 2.450 ms. In the initial refined run it remained above the width gate throughout the sampled 0.6125 ms field-off interval. At 3.0625 ms, it gave +0.2706% adjusted width and +0.00349% adjusted peak current. Twenty-three of 36 individual profiles exceeded +0.020% width at the finest setting. The original elliptic and hyperbolic field lines remained trackable.

The extended refined run passed at 40 consecutive samples from 0.919 through 4.900 ms. All 24 samples strictly after shutoff passed, and the latest sample was 2.450 ms after shutoff. At that sample, the mean width was +0.2451% and peak current was −0.0207% relative to the matched control, after the numerical allowances. Twenty-five of 36 stations individually exceeded +0.020% width on the finest run. Individual widths ranged from −0.547% to +0.996%. The seeded island and X-line persisted through the final topology check. The short and long pulse histories matched bit for bit over their shared interval at all three resolutions.

The coarse screen gave a qualifying interval at each tested strength, speed and turn-on setting. At 40 m/s the last passing sample was at 1.838 ms and the final mean width fell to −0.0528%. The other screened speeds passed through their final samples. Fine confirmation covered nominal amplitude, half amplitude, and the shaped pulse with both observation lengths.

Run from the parent of this directory.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/field_window.py --cache /tmp/tct-field-window --output plasma/runs/field_window_screen.json
python3 plasma/field_window.py --cache /tmp/tct-field-window --refine --cases nominal pulse_and_decay --output plasma/runs/field_window_refined.json
python3 plasma/field_window.py --cache /tmp/tct-field-window --refine --cases half_strength --output plasma/runs/field_window_half_strength_refined.json
python3 plasma/field_window.py --cache /tmp/tct-field-window --cases long_decay --output plasma/runs/field_window_long_decay_screen.json
python3 plasma/field_window.py --cache /tmp/tct-field-window --refine --cases long_decay --output plasma/runs/field_window_long_decay_refined.json
```

[Coarse screen](runs/field_window_screen.json) · [Nominal and pulsed refinement](runs/field_window_refined.json) · [Half-amplitude refinement](runs/field_window_half_strength_refined.json) · [Extended field-off screen](runs/field_window_long_decay_screen.json) · [Extended field-off refinement](runs/field_window_long_decay_refined.json)

## Initial guide-flow shear

The follow-up initializes the existing periodic slab with a divergence-free guide-direction velocity proportional to `sin(2y)`, where `y` is the normalized sheet-normal coordinate. The mean velocity and the velocity at the sheet center are zero. The signed control parameter is the guide velocity at +25 mm minus the guide velocity at −25 mm. The MHD solver evolves this initial flow with its existing viscosity and magnetic coupling. Each driven pulse is paired with an unforced case with the identical initial flow, numerical grid and time step.

The prescribed moving field, nominal amplitude, 42 mm stand-off and 0.30625 ms pulse edges are inherited from the extended field-off study. Shutoff occurs at 2.45 ms and the unforced continuation ends at 4.90 ms. The established unmasked mean width and local peak-current gates still apply. These initial guide shears represent a controlled sensitivity test in the local model. DIII-D bulk-flow and pattern-speed calibration remain open.

Use a positive sign when the initial guide velocity increases toward the field source. The two sides of the velocity profile are resolved on both meshes. With the field off throughout, the coarse guide-shear controls gave the same sampled sheet widths and peak currents as the zero-shear control to within numerical roundoff. The seeded island and its associated saddle are checked at four times in each refined run.

| Initial jump across 50 mm | Passing samples after shutoff | Final mean width change | Final peak-current change |
| ---: | ---: | ---: | ---: |
| −85 m/s | 14/24 | −0.573% | +0.199% |
| −55 m/s | 20/24 | +0.0418% | +0.0779% |
| −25 m/s | 24/24 | +0.159% | +0.0456% |
| 0 m/s | 24/24 | +0.245% | −0.0207% |
| +25 m/s | 24/24 | +0.0572% | +0.00900% |
| +55 m/s | 7/24 | −0.264% | +0.560% |
| +85 m/s | 0/24 | +1.327% | +2.182% |

These are the unmasked disk results after resolution and time-step allowances, measured against the matched unforced controls. The limits are above +0.020% mean width and at most +0.100% peak-current increase. At −55 m/s, the width cleared its gate at all 24 field-off samples. Four late current excursions broke the passing interval before the final two samples recovered. At +85 m/s, the finest grid gave +3.065% mean width and +1.175% peak current at the end. The adjusted peak exceeded the current limit at every field-off sample. The original elliptic axis and hyperbolic field line persisted in all seven modeled cases at the four topology checkpoints.

`field_window.py` defaults to zero initial flow. The zero-shear case in this sweep reproduced the prior refined extended run exactly.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/field_window.py --cases long_decay --shear-m-s 0 25 -25 85 -85 --cache /tmp/tct-guide-shear --output plasma/runs/field_guide_shear_screen.json
python3 plasma/field_window.py --refine --cases long_decay --shear-m-s 0 25 -25 85 -85 --cache /tmp/tct-guide-shear --output plasma/runs/field_guide_shear_refined.json
python3 plasma/field_window.py --cases long_decay --shear-m-s 55 -55 --cache /tmp/tct-guide-shear --output plasma/runs/field_guide_shear_intermediate_screen.json
python3 plasma/field_window.py --refine --cases long_decay --shear-m-s 55 -55 --cache /tmp/tct-guide-shear --output plasma/runs/field_guide_shear_intermediate_refined.json
```

[Coarse sweep](runs/field_guide_shear_screen.json) · [Coarse ±55 m/s runs](runs/field_guide_shear_intermediate_screen.json) · [Refined sweep](runs/field_guide_shear_refined.json) · [Refined ±55 m/s runs](runs/field_guide_shear_intermediate_refined.json)

## Deliberate island-axis crossing

The target is the elliptic field line of the seeded island at the axial cut used by the Poincaré map. The code solves for that axis on each mesh before placing the trajectory. It also finds both intersections of the initial projected separatrix with the sheet-normal line through the axis. The nominal island thickness on that line is 54.25 mm.

The centered trajectories cross from 70 mm above the axis to 70 mm below it in 7.34 ms, with 35.76 m/s peak normal speed. The standard solid diameter is 46 mm. A second solid pass uses a 60 mm diameter, greater than the initial local normal thickness, while retaining the same aim and speed. The offset control travels on the same normal trajectory 46 mm away in the sheet plane. An unforced control and centered field-only and solid-plus-field cases distinguish the effects of the moving field and momentum coupling.

The model begins at zero flow. The solid is a smooth momentum penalty, and the induction equation evolves magnetic field throughout the grid, including inside the mask. The model prescribes the trajectory and tapers coupling at the ends of the pass, away from the axis. The simulated sphere occupies only a local part of the field-aligned island. Guidance authority for this normal trajectory and the electromagnetic boundary of a real probe remain open.

The comparison checks topology at entry, before the crossing, and at three times after the applied coupling has ended. It follows the original elliptic axis and its saddle, searches neighboring seeds for additional one-turn field lines, and independently classifies critical points of the projected in-plane flux on the cut. A planar root alone gives evidence about the slice. The one-turn field-line map tests continuity along the modeled guide direction. The comparison uses the unforced run to measure local peak-current and sheet-width changes after the probe clears the island.

The refined search also seeds the line map at the projected critical points. The last level doubles the axial integration points from 64 to 128 and halves the time step on the 80 × 64 × 64 mesh. A synthetic field with two nearby elliptic axes verified that the combined diagnostics can recover a pair when present. The line search tests fixed points that close after one axial period. The original flux-contrast proxy is reported only when its projected roots remain near both original locations.

| Case | Projected centers at clearance, +1.22 ms and +2.45 ms | Stable one-turn axes found at those times | Final local peak current relative to unforced |
| --- | --- | --- | ---: |
| Unforced | 1, 1, 1 | 1, 1, 1 | 1.00× |
| Centered 46 mm solid | 3, 3, 3 | 0, 0, 0 | 4.78× |
| 46 mm-offset solid | 2, 3, 3 | 0, 0, 0 | 5.38× |
| Centered 46 mm solid with field | 3, 3, 3 | 0, 0, 0 | 4.77× |
| Centered 60 mm solid | 3, 3, 3 | 0, 0, 0 | 5.85× |

The two fine time steps agree on all entries for the topology counts above. Before contact, the 46 mm centered run's tracked axis was 0.23 mm from its initial aim point. The shift was 0.49 mm in the 60 mm run. The centered routes cross the initial axis exactly in the prescribed geometry. The coarse field-only case retained one stable one-turn axis at all three post-pass checks.

The solid passes produced substantial deformation and several centers in the cut. The sampled 3D line search did not recover either the original stable axis or a set of stable daughter axes after the solid passed. The offset crossing also produced that outcome while crossing the island away from the axis. A persistent three-dimensional split remains unverified. The post-pass current increase was large on all three numerical levels, and too few common late width profiles survived for a whole-region width claim.

Run from the parent of this directory.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/island_crossing.py --cache /tmp/tct-island-crossing --output plasma/runs/island_crossing_screen.json
python3 plasma/island_crossing.py --cache /tmp/tct-island-crossing --refine --cases centered_solid offset_solid centered_combined wide_centered_solid --output plasma/runs/island_crossing_refined.json
```

[Crossing screen](runs/island_crossing_screen.json) · [Refined solid crossings](runs/island_crossing_refined.json)

## Energy budget for the island crossings

The energy audit repeats the island-axis experiment with the same initial field, trajectories, force and field amplitudes, and numerical time steps. Each driven run has an unforced control at the same resolution. The audit samples every 0.102 ms and integrates over the 7.34 ms crossing and 2.45 ms of recovery.

The resolved kinetic and plasma magnetic energy balance is $\Delta(E_K+E_B)=W_{\rm body}-D_{\rm slip}-D_\eta-D_\nu$. The first two terms give the net work of the imposed moving mask on the resolved fluid. The other terms are volume-integrated resistive and viscous dissipation. The prescribed field transfers energy between the two solved fields through the Lorentz and induction terms. The generator and its energy cost are outside this model. The local diagnostic integrates plasma $\eta|\mathbf J|^2$ over a cylinder with a 75 mm radius and a 50 mm half-height along the sheet normal. The cylinder stays centered at the initial island axis on the crossing plane and includes cells occupied by the mask.

| Forcing | Domain-wide resistive dissipation in recovery | Local resistive dissipation in recovery |
| --- | ---: | ---: |
| Centered 46 mm solid | +51.62% | 4.68× baseline |
| Centered 60 mm solid | +76.45% | 5.17× baseline |
| Centered field only | +0.0051% | +0.102% |

Recovery begins when the applied forcing ends. The table uses the 80 × 64 × 64 mesh with the halved time step. The recovery comparisons changed by less than 0.07 percentage points when the time step was halved on that mesh. The coarse offset and solid-plus-field controls also increased domain-wide resistive dissipation in recovery, by 51.34% and 54.30% respectively. The energy balance residual stayed below 0.005% of the budget scale in every reported interval. The scale is the sum of absolute body work, penalty slip, resistive dissipation and viscous dissipation over the interval.

The budget uses normalized MHD energy units. The simulation has a periodic domain with no thermal transport or material boundary. It quantifies work and dissipation in the solved fields. Assigning an energy in joules to a wall or divertor per ELM requires time-resolved boundary heat flux and an identified ELM in a model with those surfaces.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/island_energy.py --cache /tmp/tct-island-energy --output plasma/runs/island_energy_screen.json
python3 plasma/island_energy.py --cache /tmp/tct-island-energy --refine --cases centered_solid centered_field wide_centered_solid --output plasma/runs/island_energy_refined.json
```

[Six-case screen](runs/island_energy_screen.json) · [Refined centered crossings](runs/island_energy_refined.json)

## Absorbing-endplate heat pulse

The matched comparison launches the same unit heat pulse in all cases immediately at clearance, 1.224 ms later, or 2.447 ms later. The source is centered on the initial island axis in the original axial cut. The two packets have Gaussian widths of 12 × 6 mm and 24 × 12 mm, truncated at 2.5 standard deviations in each transverse coordinate. Each release is a separate comparison on a common magnetic history. The endplates are perpendicular to the guide direction at 80 mm or 157 mm on either side of the launch plane. The perpendicular sides are periodic.

The magnetic field is frozen during heat transport. Each release sample follows its magnetic field line in both directions until the first plate intersections. The heat diffuses along the resulting constant-area path with spatially uniform parallel diffusivity and perfectly absorbing endpoints. The packet split and arrival history follow the absorbing 1D diffusion solution. A sample is marked unresolved if either direction has no intersection within 0.60 m of path length. The total deposited fraction is counted across both plates. Peak fluence is the maximum on either plate after 10 mm Gaussian smoothing of the deposited footprint.

Time after each heat release is expressed as $\theta=\chi_\parallel t/d^2$, where $d$ is the plate half-gap. Both-plate energy integrated up to $\theta=1$ measures how much of the pulse arrives within a common diffusion window. Eventual peak fluence measures the largest local accumulated dose per unit of injected heat. For a pulse with all field lines connected to the plates, the two plates together ultimately receive all the injected heat in this model. The resolved MHD resistive and viscous dissipation from the previous audit does not feed this pulse. The model prescribes the release and omits thermal feedback, cross-field heat transport, sheath physics, radiation, and tokamak divertor geometry.

The straight-field benchmark checks the analytic diffusion arrival curve and the 50/50 pulse split. The tilted-field benchmark checks the endpoint locations and lengths, and an unequal-length test checks the non-symmetric heat split. Refinement increases the magnetic mesh from 64 × 52 × 52 to 80 × 64 × 64 and the Sobol sample count from 8,192 to 32,768 per packet. The field-line trace step falls from 4 mm to 2 mm.

| Centered crossing case | Pulse energy on both plates by $\theta=1$ | Change in peak fluence by $\theta=1$ | Change in eventual peak fluence |
| --- | ---: | ---: | ---: |
| Unforced | 84.5% to 88.5% | Reference | Reference |
| 46 mm solid | 38.1% to 64.7% | −71.7% to −28.2% | −24.5% to +40.6% |
| 46 mm solid with field | 36.9% to 61.4% | −77.8% to −31.4% | −34.9% to +50.9% |
| 60 mm solid | 33.7% to 50.5% | −75.9% to −33.2% | −37.5% to +56.6% |
| Field only | 84.4% to 88.5% | −2.03% to +0.11% | −2.03% to +0.11% |

The ranges cover all 12 combinations of packet width, plate gap and release time on the finer mesh. The comparison uses the same combination in the unforced run. All traced paths resolved at both ends. The early energy reduction for all solid cases agreed within 1.81 percentage points between numerical levels. The eventual hotspot response had both signs at both levels and individual fluence comparisons moved by as much as 36.5 percentage points under joint refinement. Treat the short-window delay as the numerical result and the eventual hotspot values as geometry- and resolution-sensitive. By $\theta=4$, the solid cases had delivered 90.1% to 98.9% of the prescribed heat on the finer mesh, with the rest following later.

Run from the parent of this directory.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/island_heat_snapshots.py --cache /tmp/tct-heat-fields --levels 0 1 --cases unforced centered_solid centered_field centered_combined wide_centered_solid
python3 plasma/island_heat.py --cache /tmp/tct-heat-fields --cases centered_solid centered_field centered_combined wide_centered_solid --output plasma/runs/island_heat_screen.json
```

[Heat-pulse results](runs/island_heat_screen.json)

## Self-evolving pressure release

The absorbing-endplate test starts from a prescribed heat pulse. This follow-up initializes the same seeded magnetic island together with a perturbed pressure layer and evolves the release. The run compares the same trajectories, including the 46 mm and 60 mm solids, with the no-probe control. A second no-probe control disables the pressure-curvature drive. The layer starts from the same condition within each numerical level, and the model applies no pedestal refill or prescribed pulse timing.

The normalized thermal energy density $h$ is advected by the MHD flow. The heat update uses a conservative, slope-limited finite-volume flux and a small isotropic diffusivity. A curvature force proportional to $h$ drives sheet-normal motion and exchanges energy with the thermal field. The domain-mean force is removed to keep the uniform pressure component from accelerating the slab. The model returns resolved resistive and viscous dissipation, $\eta|\mathbf J|^2 + \nu|\boldsymbol\omega|^2$, to the thermal field. A localized sink on the outer side of the pressure layer removes thermal energy above the initial background. The sink represents open-edge exhaust. Its time integral measures the energy escaping the simulated plasma. The sink has finite width and a prescribed loss rate. It supplies neither a divertor footprint nor a dimensional calibration.

The integrated energy balance is $\Delta(E_K+E_B+E_h)=W_{\rm body}-D_{\rm slip}-E_{\rm exhaust}$. The momentum penalty can add energy, while the associated slip dissipation leaves the resolved fields. The no-drive run gives a comparison for leakage and background heating. The model uses the first rise and fall in exhaust power to test whether the imposed crossing changes the pressure-driven release. A single loaded pressure layer supports comparison of energy escaped over a common window, peak exhaust power and release timing. Repeated ELMs and wall loading in joules require a reloading pedestal and resolved target geometry.

The code reports cumulative exhaust, kinetic, magnetic, and thermal energy histories, penalty work and slip, resistive and viscous heating, and thermal-to-kinetic conversion. The time scale is inherited from the island replay. The curvature, diffusivity, and loss coefficients are normalized model choices.

| Probe case | Escaped energy by 14.68 ms | Change versus no probe | Window peak power versus no probe |
| --- | ---: | ---: | ---: |
| Unforced | 0.19073 | Reference | Reference |
| 46 mm centered solid | 0.33792 | +77.17% | +108.97% |
| 46 mm offset solid | 0.33531 | +75.80% | +108.75% |
| 46 mm centered solid with field | 0.34111 | +78.84% | +110.52% |
| 60 mm centered solid | 0.46798 | +145.36% | +227.36% |
| Centered field only | 0.19073 | +0.00065% | −0.00265% |

These results use the finer 64 × 52 × 52 mesh. The coarse 48 × 40 × 40 mesh agreed on the direction of every solid-probe change. Refinement halved the time step. The no-probe pressure-driven run peaked at 7.14 ms, and its curvature-disabled control had no resolved interior peak. The 46 mm solid peaked at 3.67 ms. The 60 mm solid had two resolved interior maxima and was still climbing at the end of the comparison. Its entry in the table gives the maximum observed in the window.

With curvature disabled, the 46 mm and 60 mm solids still increased exhaust compared with the curvature-disabled no-probe run. Enabling curvature increased the cumulative exhaust by 0.05254 without a probe, 0.11540 with the 46 mm solid, and 0.21656 with the 60 mm solid. These paired differences measure the response to the curvature term in the coupled model. All 18 runs kept the thermal energy density positive. The largest sampled energy-balance residual was 0.0052% of the budget scale across the two levels, using cumulative absolute body work, slip, and escaped energy for that scale.

The earlier endplate experiment measured the arrival of a fixed pulse. The self-evolving calculation measures how much leaves the pressure layer, and the solid crossings increased that amount in the tested conditions. The two model stages use different heat transport and boundary treatments. The estimated exhaust here has no calibrated wall-deposition value.

Run from the parent of this directory.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/island_release.py --cache /tmp/tct-pressure-release --levels 0 --output plasma/runs/island_release_screen.json
python3 plasma/island_release.py --cache /tmp/tct-pressure-release --levels 1 --output plasma/runs/island_release_refined.json
```

[Coarse pressure-release runs](runs/island_release_screen.json) · [Refined pressure-release runs](runs/island_release_refined.json)

### Verification of the pressure-release result

The audit recomputes the peak exhaust power and total escaped energy from the recorded histories. It also independently integrates the sampled exhaust-power trace by the trapezoidal rule and checks the energy balance at every recorded time. The fixed-pulse audit checks the accounting of both plates and reproduces the early arrival fractions from the same normalized time.

The step-size check uses the same 64 × 52 × 52 mesh and loss region as the refined runs and halves the time step again. The loss-region check holds the 48 × 40 × 40 mesh, the 23 mm Gaussian width, the loss rate, and the other model settings fixed. It moves the loss-region center from its original 64 mm position to 48 mm and 80 mm, measured outward from the sheet center. Every setting has its own matched no-probe control. All runs use the same 14.68 ms window.

At the half time step, escaped energy increased by 77.171% for the 46 mm solid and 145.361% for the 60 mm solid. Both changes agree with the previous fine-mesh values to within 0.002 percentage points. The field-only change remained below 0.001%. Across all five pressure-release receipts, the independent integration reproduced the stored escaped energy to within 0.0034%, and the largest sampled energy-balance residual was below 0.0057% of the corresponding budget scale.

| Distance of loss center from sheet | Unforced escaped energy | 46 mm escaped energy change | 60 mm escaped energy change |
| --- | ---: | ---: | ---: |
| 48 mm | 0.49057 | +37.25% | +56.93% |
| 64 mm | 0.19174 | +77.12% | +150.07% |
| 80 mm | 0.14522 | +105.61% | +344.51% |

Both solids increased modeled escaped energy at every tested loss placement. The background escape also changes with placement. Across the three coarse runs the excess over the matched control was 0.148 to 0.183 normalized units for the 46 mm solid and 0.279 to 0.500 for the 60 mm solid. At the 80 mm placement, both solid runs reached their highest sampled exhaust power at the end of the comparison window. The percentages describe this model and time window. Wall energy in joules per ELM requires a calibrated target geometry and heat-flux measurement.

Run from the parent of this directory.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/island_release.py --cache /tmp/tct-pressure-release --levels 2 --cases centered_solid wide_centered_solid centered_field --output plasma/runs/island_release_half_step.json
python3 plasma/island_release.py --cache /tmp/tct-pressure-release --levels 0 --cases centered_solid wide_centered_solid --exhaust-center .48 --output plasma/runs/island_release_exhaust_inboard.json
python3 plasma/island_release.py --cache /tmp/tct-pressure-release --levels 0 --cases centered_solid wide_centered_solid --exhaust-center .80 --output plasma/runs/island_release_exhaust_outboard.json
python3 plasma/island_release_audit.py plasma/runs/island_release_{screen,refined,half_step,exhaust_inboard,exhaust_outboard}.json --heat plasma/runs/island_heat_screen.json
```

[Half-time-step runs](runs/island_release_half_step.json) · [Inboard loss-region runs](runs/island_release_exhaust_inboard.json) · [Outboard loss-region runs](runs/island_release_exhaust_outboard.json)

## Measured outer-divertor energy reference

The fixed-pulse replay gives a cumulative arrival curve. At its earliest sampled diffusion time, $\theta=0.125$, the fine-grid solid cases had already delivered 0.06% to 1.69% of the prescribed pulse for the 46 mm solid and 0.04% to 0.33% for the 60 mm solid. The unforced arrivals were 6.65% to 8.60%. The model leaves the parallel diffusivity uncalibrated. Its time variable $\theta=\chi_\parallel t/d^2$ cannot establish a probe arrival time in milliseconds without the physical transport and geometry. For a repeated measurement, report the times to 10%, 50%, and 90% of accumulated excess energy relative to a common release trigger.

The dimensional reference uses the JET Type I ELM plotted in figure 4.2.2-2 of *Chapter 4, Power and particle control*. It reads the vector paths for the infrared-derived outboard-divertor power and accumulated energy, along with the figure's inter-ELM background trend. The power integration over −0.90 to +2.10 ms gives **51.824 kJ** of excess energy. Reading and background-correcting the accumulated-energy curve over that interval gives **51.838 kJ**. Both curves come from the same experiment. Shifting the integration endpoints over the tested windows gives 51.16 to 52.11 kJ. The target received the middle 80% of that energy over 1.43 ms, from 0.282 ms before to 1.144 ms after the figure's zero near peak power. The energy range measures integration-window sensitivity. The plotted power and cumulative-energy curves share their underlying thermography calibration. [Published JET figure](https://pure.mpg.de/rest/items/item_2143150/component/file_2143149/content#page=23) · [Experimental paper](https://doi.org/10.1016/S0022-3115(02)01477-0)

For a probe shot, wall deposition in joules requires time-synchronized, calibrated surface-normal heat flux and the corresponding surface areas. Integrate background-subtracted heat flux over each observed surface and then over the full event window. Report the measured surface coverage and the timing and spatial uncertainty. Repeat with and without the probe under matched plasma conditions. The JET reference covers one outboard target in an experiment without the proposed probe. The pressure-release receipts contain normalized energy escaping to a modeled sink. They supply no measurement of probe-induced deposition.

Run from the parent of this directory with PyMuPDF, NumPy and SciPy installed.

```sh
curl -fL 'https://pure.mpg.de/rest/items/item_2143150/component/file_2143149/content' -o /tmp/tct-jet-power-control.pdf
python3 plasma/jet_outer_target_reference.py /tmp/tct-jet-power-control.pdf --output plasma/runs/jet_outer_target_reference.json
```

[JET reference calculation](runs/jet_outer_target_reference.json)

## Route the modeled pressure exhaust to absorbing targets

This calculation connects the evolving-pressure release history to the absorbing-target transport calculation. Each approximately 0.102 ms release interval uses the actual energy removed by the pressure model's outer sink over that interval. The release is piecewise constant. Every 0.816 ms, the solver records the spatial distribution of the removed heat and the magnetic field, including the imposed probe field when active. For each location sampled from the exhaust distribution, the calculation traces the field line in both directions and assigns an absorbing diffusion response. The field is frozen only for the transport of energy released in that snapshot's interval. The source strength, spatial weights and magnetic field can change between intervals.

The two idealized plates cut the periodic slab at axial positions one period apart. The second test shifts both plates by a quarter period relative to the probe path. Each layout sweeps the assumed half-gap diffusion time $d^2/\chi_\parallel$ from 0.25 to 30 ms. Those time scales are model inputs. The published JET measurement supplies a dimensional reference for measurement, with no conversion of this reduced model's escaped energy to joules or calibration of its transport time.

The calculation convolves the time-resolved exhaust with the diffusion response. It reports peak power integrated over both plates, energy received by the end of the 14.68 ms release window, and the arrival times for 10%, 50%, and 90% of the traced energy. The eventual-energy bounds account for paths that fail to reach both targets within the trace limit. The model includes perfect absorption at the plates and omits radiation, cross-field transport during propagation, material temperature response, and power per unit target area. It follows the exhaust released inside the recorded window, including background loss above the model floor, and leaves later plasma release outside the calculation.

The diffusion kernel matches the earlier two-ended analytic solution. A rectangular release with a known delay distribution checks the convolution and energy conservation. Refinement increases magnetic and pressure resolution from 48 × 40 × 40 to 64 × 52 × 52, halves the pressure time step and the field-line trace step, and increases samples per release snapshot from 1,024 to 4,096.

| Probe case | Change in peak power on both plates | Change in energy received by 14.68 ms | Change in eventual energy from the tracked release |
| --- | ---: | ---: | ---: |
| 46 mm solid | +53.86% to +109.22% | +45.46% to +78.72% | +77.17% |
| 60 mm solid | +170.20% to +215.82% | +82.56% to +144.15% | +145.36% |
| Field only | −0.352% to −0.005% | −0.073% to +0.073% | +0.00065% |

The ranges cover both plate cuts and all five diffusion times on the finer level. Both solids increased peak power and energy received within the release window at all ten settings on both levels. The median arrival for the 60 mm solid moved 0.44–4.45 ms later than the matched control. The 46 mm solid changed the median by −0.27 to +3.92 ms. Field-only changes were small on both levels.

Every sampled path reached plates in both directions, and the total arrival after the transport tail matched the simulated escaped energy to within $10^{-9}$ normalized units. If a physical mechanism diverts part of that energy away from a specific measured target, equal total energy on that target would require the probe-to-control ratio of its capture fractions to fall to 0.564 or lower for the 46 mm case and 0.408 or lower for the 60 mm case. A timing change alone retains the full tracked load on the modeled plates. Calibrated measurements from matched probe-on and probe-off shots are needed for actual wall energy.

Run from the parent of this directory.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/island_target_snapshots.py --cache /tmp/tct-target-release --levels 0 1
python3 plasma/island_target.py --cache /tmp/tct-target-release --levels 0 --output plasma/runs/island_target_screen.json
python3 plasma/island_target.py --cache /tmp/tct-target-release --levels 1 --output plasma/runs/island_target_refined.json
```

[Coarse coupled runs](runs/island_target_screen.json) · [Refined coupled runs](runs/island_target_refined.json)

## Weaker momentum coupling and earlier field forcing

The first screen holds the pressure model, target cuts and five transport times fixed. Two cases use the same 46 mm moving mask as before with its momentum penalty set to 5% or 20% of the original. The mask fractions are coupling strengths in the slab solver. The cases do not prescribe a different probe mass or diameter.

The field cases retain the same localized source profile. The nominal pass and a pass at four times its field amplitude center the source at the initial island axis at 3.67 ms. Earlier field-only passes compress the active window from 7.34 ms to 4.08 ms, centering the source at 2.04 ms. Those passes use four or eight times the nominal amplitude in either polarity. Earlier timing and the faster passage of the field pattern are both part of this comparison.

The initial condition and 14.68 ms release window match the preceding pressure and target transport runs. A candidate passes the screen only if its worst-case peak target power and eventual target energy each fall at least 1% below the matched no-probe control across both target cuts and all five transport times. Eventual energy uses the treated upper bound and control lower bound when a trace remains unresolved. The 1% threshold is a screening choice. We also record smaller changes for each case.

The force law represents the momentum effect of a prescribed crossing. Its prescribed magnetic component remains a localized field. The two ideal absorbing plates measure aggregated power and energy in normalized units. Verification of wall heating per unit area or experimental energy per ELM requires different diagnostics.

The topology follow-up examines the two strongest early field passes and the unforced control at 2.04, 4.49 and 8.56 ms. The first sample is at center crossing with the field on. The last two samples follow shutoff. The diagnostic searches for elliptic axes on the one-turn magnetic field-line map and uses the projected in-plane critical points as additional seeds. Where the axial field changes sign the one-turn map is undefined in its axial-coordinate parameterization. In that case the planar critical points are still reported.

| Refined case | Eventual target energy change | Peak target power change across the ten transport settings |
| --- | ---: | ---: |
| 5% momentum coupling | +3.88% | +0.81% to +7.65% |
| 20% momentum coupling | +23.49% | +12.85% to +37.13% |
| Nominal time, 4× field | +0.0099% | −0.38% to +0.13% |
| Early, 8× field | +0.0096% | −0.58% to +0.28% |
| Early, reversed 8× field | +0.0140% | −0.51% to +0.30% |

No tested case passed the screen. Both momentum cases increased peak power in all settings on both meshes. On the coarse grid every field-only case changed eventual energy by less than 0.023%. The 8× positive field retained one elliptic axis at each sample. With reversed polarity the projected slice showed two centers during the pass, while the guide field reversed and prevented classification with the one-turn map. Both meshes recovered one elliptic axis after shutoff at both sampled times. This result leaves persistent island breakup unverified.

Run from the parent of this directory.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/island_actuation_screen.py --cache /tmp/tct-actuation --level 0 --output plasma/runs/island_actuation_screen.json
python3 plasma/island_actuation_screen.py --cache /tmp/tct-actuation --level 1 --cases momentum_05 momentum_20 field_4x early_field_8x early_field_reversed_8x --output plasma/runs/island_actuation_refined.json
python3 plasma/island_actuation_topology.py --cache /tmp/tct-actuation --output plasma/runs/island_actuation_topology.json
```

[Coarse actuation sweep](runs/island_actuation_screen.json) · [Refined actuation sweep](runs/island_actuation_refined.json) · [Magnetic-axis checks](runs/island_actuation_topology.json)

## Stationary external-current fallback

This screen keeps the pressure evolution, release window and absorbing-target calculation from the probe comparison. Two prescribed, stationary current layers sit 85 mm from the center on either side of the slab, with 7.5 mm Gaussian standard deviations. The current is the curl of a scalar pattern times the sheet-normal unit vector. The model computes its magnetic field by solving the periodic magnetostatic equation in Fourier space. It tests a field uniform along the guide direction in two polarities and in spatial quadrature, plus two polarities of a helical field with one period along the guide direction. All driven cases use the same peak midplane normal-field magnitude, 0.06 in model units, and fade to zero by 7.34 ms.

The current-sheet diagnostic subtracts the prescribed magnetic field and measures the plasma current around the island. It compares full width at half maximum and the largest sampled peak current at 36 paired stations. A qualifying frame needs a mean width increase above 0.020%, after subtracting the error measured on the translated synthetic sheet, and a peak-current increase of at most 0.100%. The screen calls for three consecutive qualifying driven snapshots and checks that both peak power and eventual energy on the idealized targets stay at or below their matched baseline across the ten transport settings.

Two additional fixed-field passes test a 45° shift of the base spatial pattern and an earlier shutoff at 5.71 ms. They use the same peak field as the first screen. The prescribed field enters the plasma Lorentz and induction terms through the total magnetic field. The slab model omits the coil circuit and its inductive electric field, conducting-wall screening, and divertor loads calibrated in physical units.

| Refined field case | Total target energy | Peak target power across the ten transport settings | Qualifying driven snapshots |
| --- | ---: | ---: | ---: |
| Base spatial phase | +22.54% | +10.89% to +57.63% | 1 of 4 |
| 45° shift | −1.94% | +0.22% to +7.23% | 0 of 4 |
| 90° shift | −17.78% | −2.90% to +6.59% | 0 of 4 |
| Earlier shutoff | +16.32% | +7.31% to +45.65% | 1 of 3 |
| Helical, positive polarity | +1.90% | −3.11% to +2.75% | 0 of 4 |

No drive met the joint criteria. The base phase widened the sheet by 0.78% at 2.04 ms on the finer mesh, while sampled peak current fell by 0.022%. At 3.67 ms the width change flipped from +1.71% on the coarse mesh to −0.29% on the refined mesh. The 90° shift reduced integrated target energy on both meshes, while on the finer mesh it narrowed the sheet by up to 16.67% during the pulse and raised the sampled peak current by up to 15.28% during the pulse. Its peak target power rose in some transport settings. The refined helical case had 35 paired stations at two sampled times, and those frames were ineligible.

Run from the parent of this directory.

```sh
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
python3 plasma/island_stationary_field.py --cache /tmp/tct-fixed-field --level 0 --output plasma/runs/island_stationary_field_screen.json
python3 plasma/island_stationary_field.py --cache /tmp/tct-fixed-field --level 1 --cases fixed_positive fixed_quadrature fixed_intermediate fixed_early_shutoff helical_positive --output plasma/runs/island_stationary_field_refined.json
```

[Coarse stationary-field screen](runs/island_stationary_field_screen.json) · [Refined stationary-field runs](runs/island_stationary_field_refined.json)
