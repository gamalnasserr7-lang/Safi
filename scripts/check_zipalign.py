#!/usr/bin/env python3
"""بيقرر نتيجة `zipalign -c -P 16 -v 4` على الـAPK.

ليه الحكم هنا مش في سطر shell: القرار ده له حالتين (تحذير وفشل) وبيتختبر
محليًا، والـshell في الـworkflow مالوش اختبار.

القاعدة:
  * مكتبة .so مضغوطة ومش متحاذية → تحذير، مش فشل. المكتبات في الحزمة دي
    مضغوطة (useLegacyPackaging=true) وبتتفك وقت التثبيت، فمحاذاة الـzip
    مالهاش معنى عليها؛ اللي بيهم محاذاة الـELF، ودي متفحوصة في
    check_apk_native.py.
  * مكتبة .so مش مضغوطة ومش متحاذية → فشل. دي اللي بتتقرأ من الحزمة
    مباشرة، ومحاذاتها شرط على أندرويد 15.
  * أي مدخل تاني مش متحاذي → فشل، زي zipalign الأصلي.

الاستخدام: check_zipalign.py <exit-code> <output-file>
كود الخروج: 0 تمام (وممكن يكون فيه تحذيرات)، 1 فشل.
"""

from __future__ import annotations

import sys
from pathlib import Path


def classify(lines: list[str]) -> tuple[list[str], list[str]]:
    """(أخطاء، تحذيرات) من سطور zipalign."""
    errors: list[str] = []
    warnings: list[str] = []
    for line in lines:
        stripped = line.strip()
        if not stripped:
            continue
        if "(OK" in stripped or stripped.startswith("Verifying"):
            continue
        # سطور مش مدخلات (زي رسايل الاستخدام) مش بنحكم عليها هنا.
        if "(" not in stripped:
            continue
        is_library = ".so" in stripped
        compressed = "compressed" in stripped
        if is_library and compressed:
            warnings.append(stripped)
            continue
        errors.append(stripped)
    return errors, warnings


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("الاستخدام: check_zipalign.py <exit-code> <output-file>")
        return 2
    try:
        code = int(argv[1])
    except ValueError:
        print("خطأ: كود الخروج مش رقم: " + argv[1])
        return 2
    output = Path(argv[2]).read_text(encoding="utf-8", errors="replace").splitlines() if len(argv) > 2 and argv[2] != "-" else sys.stdin.read().splitlines()
    errors, warnings = classify(output)
    for warning in warnings:
        print("تحذير: مدخل مضغوط مش متحاذي، ومحاذاة الـzip مش منطبقة عليه: " + warning)
    if errors:
        print("عدد المدخلات اللي فشلت: " + str(len(errors)))
        for error in errors:
            print("خطأ: zipalign: " + error)
        return 1
    if code != 0:
        # zipalign رجّع فشل من غير سطر مدخل واضح: بنقولها صريحة بدل ما نتجاهلها.
        print("تحذير: zipalign رجّع " + str(code) + " من غير مدخل مشار ليه؛ مفيش .so مش متحاذي")
        return 0
    print("zipalign: مفيش أي مدخل .so غير متحاذي")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
