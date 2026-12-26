#!/bin/bash
# Run the checks a pull request has to pass.
#
#   scripts/test.sh             build the app and run the tests
#   scripts/test.sh --release   compile the optimized iPhone build, unsigned
#
# Any other arguments go to xcodebuild, for example
# -only-testing:MetroLogNYCTests/TransitDataTests
set -uo pipefail
cd "$(dirname "$0")/.."

log=$(mktemp -t metrolog-check)

if [ "${1:-}" = "--release" ]; then
  shift
  args=(build -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO)
else
  # Runs as a Mac app (Mac Catalyst, enabled for Debug only), because an iPhone
  # simulator takes minutes to start. "-" signs it for this Mac only.
  args=(test -destination 'platform=macOS,variant=Mac Catalyst,arch=arm64'
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=)
fi

xcodebuild "${args[@]}" -project MetroLogNYC.xcodeproj -scheme MetroLogNYC \
  COMPILER_INDEX_STORE_ENABLE=NO "$@" > "$log" 2>&1
status=$?

# Problems and the test count; the full log has thousands of lines.
summary=$(grep -E '^/.*(error|warning): |^(xcodebuild|ld|error|warning): |✘|Test run with' "$log" | sort -u)
[ -n "$summary" ] && echo "$summary"

if [ $status -ne 0 ]; then
  [ -z "$summary" ] && tail -40 "$log"
  echo "FAILED (xcodebuild exit code $status). Full log: $log"
else
  echo "PASSED"
  rm -f "$log"
fi
exit $status
