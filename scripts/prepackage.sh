#!/usr/bin/env bash
# بوابة قبل الزيب: كل حاجة تتأكد محليًا قبل ما الملف يتبعت.
# أي فشل هنا بيوقف الزيب، مش بيتبعت ويستنى CI.
set -u
cd "$(dirname "$0")/.." || exit 1
fail=0

echo "== py_compile"
python3 -m py_compile scripts/*.py scripts/tests/*.py || fail=1

echo "== python suite"
python3 -m unittest discover -s scripts/tests -t scripts/tests || fail=1

echo "== kotlin named arguments"
python3 scripts/check_kotlin_calls.py android/android/app/src/main/kotlin || fail=1

if [ "$fail" -ne 0 ]; then
  echo "prepackage: FAILED — مفيش زيب"
  exit 1
fi
echo "prepackage: ok"
