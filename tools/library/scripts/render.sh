#!/bin/zsh
# Renders library diagrams with the app's own court drawing, without a rebuild.
#   tools/library/scripts/render.sh [type]   → build/library-sources/renders/*.png
# Needs a test build once: xcodebuild … -derivedDataPath build/dd-lib build-for-testing
# (iPad mini simulator 54392A20-DA69-46EB-901D-97CB56B19FFF).
set -e
cd "$(dirname "$0")/../../.."
python3 tools/library/gen.py >/dev/null
OUT=build/library-sources/renders
rm -rf $OUT; mkdir -p $OUT
LOG=$(mktemp)
TEST_RUNNER_HOOPWISE_RENDER_LIBRARY=1 \
TEST_RUNNER_HOOPWISE_RENDER_LIBRARY_JSON="$PWD/build/library-sources/library.json" \
TEST_RUNNER_HOOPWISE_RENDER_ONLY="${1:-}" \
xcodebuild -project Hoopwise.xcodeproj -scheme Hoopwise -destination 'id=54392A20-DA69-46EB-901D-97CB56B19FFF' \
  -derivedDataPath build/dd-lib test-without-building \
  -only-testing:HoopwiseTests/LibraryAuditTests/testEveryDiagramRenders > $LOG 2>&1 || { tail -30 $LOG; exit 1; }
DIR=$(grep -o 'LIBRARY-DIAGRAMS [0-9]* → .*' $LOG | sed 's/.*→ //' | head -1)
[ -n "$DIR" ] && cp "$DIR"/*.png $OUT/ 2>/dev/null || true
echo "$(ls $OUT | wc -l | tr -d ' ') renders in $OUT"
