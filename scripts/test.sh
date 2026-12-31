#!/bin/bash
# Swift Testing ships with the Command Line Tools but isn't on the default search paths.
set -euo pipefail
cd "$(dirname "$0")/.."
D="$(xcode-select -p)/Library/Developer"
exec swift test -Xswiftc -F -Xswiftc "$D/Frameworks" -Xlinker -F -Xlinker "$D/Frameworks" \
  -Xlinker -rpath -Xlinker "$D/Frameworks" -Xlinker -rpath -Xlinker "$D/usr/lib" "$@"
