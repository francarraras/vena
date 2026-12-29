#!/bin/sh
set -eu
cd "$(dirname "$0")"

# Save six frames before the opening Orbit panel. Wipe back to those frames
# after the search, so the camera move continues across the loop boundary.
ffmpeg -hide_banner -loglevel error -nostdin -y -i Vena.mp4 -an \
  -filter_complex '
    trim=start_frame=146:end_frame=650,setpts=(PTS-STARTPTS)*3/4,fps=20,
    crop=1696:954:112:54,scale=960:540:flags=lanczos:out_color_matrix=bt601,
    format=yuv420p,split[body][intro];
    [body]trim=start_frame=6,setpts=PTS-STARTPTS[cut];
    [intro]trim=end_frame=6[lead];
    [cut][lead]xfade=transition=smoothleft:duration=0.25:offset=5.7,format=yuv420p
  ' -c:v libwebp_anim -quality 82 -compression_level 6 -loop 0 Vena.webp
