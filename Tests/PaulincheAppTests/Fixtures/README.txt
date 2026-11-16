long-gop.mp4 is a synthetic, silent 3-second H.264 test pattern at 25 fps.
It has one keyframe at the beginning and inter-predicted frames thereafter.

Regenerate with:
ffmpeg -f lavfi -i testsrc2=size=160x90:rate=25:duration=3 -c:v libx264 -g 75 -keyint_min 75 -sc_threshold 0 -pix_fmt yuv420p -movflags +faststart -y long-gop.mp4
