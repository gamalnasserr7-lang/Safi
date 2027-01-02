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

# خطوة Analyze في .github/workflows/build.yml بتشتغل من مجلد android. قبل
# كده كنت بجرّب أمر قريب منه وبمرّر الخرج على tail، فحالة الخروج اللي
# شفتها كانت بتاعة tail مش flutter analyze — والنتيجة إن البناء وصل أحمر
# لـCI مرتين. من دلوقتي الأمر هنا بنفس المجلد، وحالة الخروج بتتقرا صح.
echo "== flutter analyze (same command as CI, exit code checked)"
if ! command -v flutter >/dev/null 2>&1; then
  echo "prepackage: flutter not on PATH — analyze not run"
  fail=1
else
  # `flutter analyze` من غير أي فلاج: أشد من خطوة الـCI (اللي بتتنازل عن
  # الـinfos)، فلو ده عدّى عدّى اللي في الـworkflow كمان.
  ( cd android && flutter analyze )
  if [ $? -ne 0 ]; then
    echo "prepackage: analyze failed"
    fail=1
  fi
fi

if [ "$fail" -ne 0 ]; then
  echo "prepackage: FAILED — مفيش زيب"
  exit 1
fi
echo "prepackage: ok"
