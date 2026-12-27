# Title bar measurements, 2026-12-27

Private nested Hyprland 0.57.2 under Sway, with a separate home and D-Bus.
The previous plugin (terminal.cpp blob 1a3957c0) and the candidate used the same
compiler and optimization level (-O1). Each run used foot clients requesting
server decorations. The test checked the number of automatic bars before each
sample. Both candidate modes draw the same number here. This workload does
not measure a browser's own rendering.

At 50 windows, Automatic used 24.22% of one core during pointer movement,
against 18.23% with bars off in its run and 44.92% with the previous bars.
All Main Windows measured 30.78% against 21.67% off in its run. The three
enabled runs recorded no idle frames at 50 windows. The samples are short,
with one run per build/mode, startup activity at low counts and concurrent
memory pressure. RSS varied considerably. These observations cannot establish
a general speedup, a memory bound or a zero idle cost.

## Measurements

Each pair starts with bars off, then on. After 600 ms to settle, idle lasts
850 ms. Motion uses 160 pointer positions spaced by at least 6 ms. CPU is
process time as a percentage of one core. GPU is the compositor's DRM gfx
engine delta over elapsed time. RSS and DRM VRAM are in MiB at the end of
motion. CPU-side render times span RENDER_BEGIN to RENDER_POST, in ms.
They exclude display presentation. Open and close include process launch or
termination and polling the compositor's client list every 25 ms.

|Run|Windows|Bars|Idle CPU %|Idle frames|Motion CPU %|GPU %|RSS|VRAM|Frames|Median ms|p95 ms|Open ms|Close ms|
|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
|Previous|1|off|22.27|53|23.35|0.27|176.4|102.3|69|1.908|3.128|86.4|32.7|
|Previous|1|on|25.71|53|27.6|0.27|151.1|93.3|74|2.492|5.193|86.0|33.7|
|Previous|5|off|22.19|53|28.03|0.83|86.9|102.1|75|2.512|5.2|84.3|41.7|
|Previous|5|on|25.71|53|32.69|0.96|31.3|99.4|82|2.521|11.479|142.1|49.9|
|Previous|10|off|0.0|0|13.03|0.38|31.9|103.9|22|2.532|3.84|83.6|26.4|
|Previous|10|on|0.0|0|19.95|0.81|30.3|104.9|27|3.945|13.994|84.5|25.1|
|Previous|20|off|0.0|0|15.61|0.51|30.7|116.7|32|1.262|2.211|92.1|29.7|
|Previous|20|on|0.0|0|29.01|1.19|35.7|117.7|37|2.124|16.038|101.7|28.9|
|Previous|50|off|0.0|0|16.34|0.59|38.8|117.4|36|1.353|3.185|97.6|34.8|
|Previous|50|on|0.0|0|44.92|1.53|37.7|118.7|43|5.99|18.047|125.3|34.4|
|Automatic|1|off|26.87|53|22.41|0.25|162.7|106.7|69|1.912|3.533|357.3|111.3|
|Automatic|1|on|21.1|53|22.51|0.26|125.1|97.3|70|1.562|2.786|133.8|33.0|
|Automatic|5|off|16.36|53|22.73|0.83|56.1|106.1|69|0.79|1.687|78.1|39.9|
|Automatic|5|on|14.02|53|21.74|0.89|51.5|103.9|68|0.866|3.852|75.2|28.4|
|Automatic|10|off|13.99|47|10.14|0.33|48.6|103.4|21|0.877|1.964|86.3|29.0|
|Automatic|10|on|0.0|0|13.96|0.52|41.4|104.4|27|1.308|4.972|95.1|27.2|
|Automatic|20|off|0.0|0|14.91|0.53|37.6|112.2|33|1.211|2.709|103.8|34.1|
|Automatic|20|on|0.0|0|18.72|0.71|32.1|111.1|38|2.127|5.964|119.6|22.6|
|Automatic|50|off|0.0|0|18.23|0.57|32.5|114.9|34|1.288|3.387|87.5|22.7|
|Automatic|50|on|0.0|0|24.22|0.74|35.8|114.1|43|2.402|5.366|103.9|32.8|
|All main|1|off|22.26|53|23.63|0.23|182.3|110.1|74|1.998|4.166|84.6|107.1|
|All main|1|on|19.83|53|23.98|0.23|166.3|95.3|72|2.013|3.517|185.3|228.6|
|All main|5|off|26.87|53|27.25|0.85|143.4|104.1|73|2.118|5.168|82.3|29.8|
|All main|5|on|23.33|53|30.12|0.85|143.0|101.9|76|2.098|7.028|84.7|32.3|
|All main|10|off|8.16|16|11.09|0.34|87.2|101.4|21|1.978|3.401|129.4|38.3|
|All main|10|on|0.0|0|20.01|0.5|79.3|102.9|27|3.357|8.537|570.3|502.6|
|All main|20|off|0.0|0|35.84|0.41|66.0|110.2|34|4.2|37.691|92.9|28.5|
|All main|20|on|0.0|0|21.57|0.69|50.8|109.1|38|2.607|8.503|143.5|41.4|
|All main|50|off|0.0|0|21.67|0.61|36.8|112.4|37|2.295|6.26|101.6|25.7|
|All main|50|on|0.0|0|30.78|0.74|35.5|111.4|43|3.705|7.852|158.1|29.2|

## Focus and repeated opening

A separate candidate run alternated focus between two windows by address.
Each value is the median of six dispatches including two hyprctl invocations
per change, one to dispatch and one to verify the active window. This measures
the command round trip in ms, including process overhead. Two windows are the
minimum for a focus change.

|Windows|Disabled|Automatic|All main|
|---:|---:|---:|---:|
|2|49.00|46.10|42.80|
|5|45.95|57.80|48.55|
|10|59.90|49.80|53.25|
|20|59.20|46.15|58.30|
|50|63.45|63.05|68.60|

After closing the workload, each enabled run opened and closed a single
client 15 times. Compositor RSS in MiB after each close appears below.
No sustained growth was visible in this short check. A longer soak would
be needed to rule out leaks.

- **Previous** 30.52, 30.52, 30.52, 30.05, 30.05, 30.05, 30.05, 29.95, 29.89, 29.88, 29.85, 29.83, 29.78, 29.70, 29.48
- **Automatic** 28.62, 28.62, 28.29, 28.29, 28.29, 28.18, 28.18, 28.18, 28.18, 28.18, 28.18, 28.18, 28.18, 28.18, 28.18
- **All main** 28.31, 28.31, 28.31, 28.31, 28.31, 28.31, 28.31, 28.31, 28.31, 28.31, 28.31, 28.31, 28.31, 28.31, 28.31

## Functional checks

The private desktop test exercised the Dock policies, shell restart, dragging,
maximize and restore. Settings controls passed at scales 1 and 1.25. A separate
probe checked Kitty and verified that a hidden class stayed hidden after a
client restart. Hyprland awarded the test client a server frame even when it
preferred client decorations. This does not verify Ardia's actual frame.

The separate glass comparison failed for both the previous and candidate
plugins. On black in dark mode the mean absolute RGB differences between
opaque and translucent clients were 27.20, 27.20 and 28.15 (limit 1.5).
Visual equivalence of these two backgrounds remains unverified.
