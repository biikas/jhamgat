# Stock footage (Pexels License: free for commercial use, attribution not required)
Pexels IDs (https://www.pexels.com/video/<id>/):
- 15318696  Kathmandu city view
- 36032345  Kathmandu street (vertical)
- 37069651  Jhol momo and chowmein (vertical)
- 7927063   People eating together
- 3252649   Group of people using cellphones
- 19351685  Lakeside Pokhara (by Pranish Shrestha)
- 4625286   Friends with phones outdoors
Pexels guidelines: don't imply the people shown endorse Jhamgat, and don't sell the clips unaltered.
Music and sound effects: original, synthesized in code (audio.py). App screens: Jhamgat.

Re-fetching: `raw/` and `clips/` aren't kept in git. Download each original with
`curl -L -o raw/<file>.mp4 https://www.pexels.com/download/video/<id>/`, then run `./prep_clips.sh`.
