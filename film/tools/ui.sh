#!/bin/bash
# ui.sh <out name> <from> <to> <px> [fonts folder]   Photographs the real app on the film's clock.
F=~/Library/Caches/eosyn-film; cd "$(dirname "$0")/../ui" || exit 1; mkdir -p "$F/ui/$1"
~/Development/flutter/bin/flutter test --no-pub --dart-define=OUT="$F/ui/$1" --dart-define=FONTS="${5:-$F/fonts}" --dart-define=PICS="$F/pics" --dart-define=FROM="$2" --dart-define=TO="$3" --dart-define=PX="$4" test/film_test.dart 2>&1 | grep -E "Exception|thrown|Failed|Expected|All tests|\[E\]"
