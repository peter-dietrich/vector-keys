# First-pass acceptance checklist

- Build with Xcode on macOS 13+; verify app name, icon and bundle ID.
- Launch; select every experience and switch between all three activities.
- Discovery: press correct, wrong, repeated and unassigned keys; confirm feedback and per-key denominators; test Space and number groups.
- Sequence: complete several codes; verify progression to longer codes and retries without lost progress.
- Navigator: reach six beacons; test all four boundaries; compare accepted movement count with actual steps.
- Pause/resume via button and Escape; confirm active duration excludes pauses; end early and inspect incomplete prompt results.
- Verify app does not consume Command shortcuts or keyboard events in another application; check multiple windows and Help sheet.
- Verify focus behavior, accessibility with VoiceOver, keyboard traversal and macOS Slow Keys / Sticky Keys. Confirm larger text fits at minimum window size.
- Test active non-US keyboard layout: prompt matches typed letters but on-screen US layout is explicitly labeled; alternate layout diagrams are not implemented.
- Confirm no session data persists after closing app. Inspect privacy assumptions before introducing named players.
- Test CI; only publish signed release after macOS smoke test and signing/notarization success.

## Measurement limits

Results are descriptive game observations. The first-attempt accuracy denominator includes all presented prompts, even incomplete ones; the mean timing measures successful completion, not reaction time. The engine does not infer hand/finger use, clinical deficits, independent task completion or transfer to daily living. Navigation movement is counted separately. No age norms or clinical thresholds are applied. The prototype does not implement validated measurement protocols or patient records.
