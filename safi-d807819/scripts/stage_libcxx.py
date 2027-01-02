#!/usr/bin/env python3
"""بيحط libc++_shared.so في jniLibs قبل بناء الـAPK.

ليه: Flutter بيوصل الـC++ استاتيكيًا ومابيشحنش libc++_shared.so دايمًا
(upstream #369)، وتسع مكتبات في قافلة ffmpeg بتطلبه في DT_NEEDED (libgme،
libgraphite2، libopenmpt، librubberband، libsrt، libvmaf، libx265، libzimg،
libzmq). لو مش في الحزمة، تحميلها بيفشل على الجهاز.

الأولوية: نسخة الـAAR نفسها (جوّه libpython.zip.so في usr/lib، ١٢٥٣٥٤٤ بايت)،
لأن المكتبات التسعة دي اتبنت بنفس الـNDK اللي بنى النسخة دي — فمفيش فرق نسخة.
لو النسخة دي مش متوافقة مع 16 ك.ب أو ناقصة رموز، بناخد نسخة الـNDK اللي
الـworkflow سطّبها (r28 أو أحدث) بعد التأكد إنها متوافقة وبتغطي نفس الرموز.

الاستخدام:
  python3 scripts/stage_libcxx.py --ndk "$ANDROID_NDK_HOME"
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from stage_ffmpeg_jnilibs import (  # noqa: E402
    OUT_DIR,
    LibSource,
    _dynamic_symbols,
    elf_layout_problems,
    elf_min_load_align,
    elf_needed,
    fetch_aar,
    undefined_required,
)

LIBCXX = "libc++_shared.so"
# __cxa_atexit و__cxa_finalize في libc مش في libc++_shared، فلو حسبناهم
# هنا كل نسخة كانت هتبان ناقصة. المهم رموز std نفسها.
CXX_PREFIXES = ("_ZNSt3__1", "_ZSt", "_ZNKSt3__1", "_ZNSt9")


def staged_blobs() -> dict[str, bytes]:
    if not OUT_DIR.is_dir():
        return {}
    return {
        path.name: path.read_bytes()
        for path in sorted(OUT_DIR.iterdir())
        if path.name != LIBCXX
    }


def consumers(blobs: dict[str, bytes]) -> list[str]:
    return sorted(name for name, blob in blobs.items() if LIBCXX in elf_needed(blob))


def missing_symbols(blobs: dict[str, bytes], runtime: bytes) -> list[str]:
    """رموز C++ مطلوبة GLOBAL ومش موجودة في أي مكتبة هتتشحن.

    المقارنة مع اتحاد المكتبات المشحونة كلها مش مع libc++_shared لوحده:
    بعض الرموز بتتعرّف في المكتبة اللي بتطلبها نفسها أو في مكتبة تانية
    في القافلة، ولو قارنّاها بالـruntime بس بنطلع نواقص وهمية.
    """
    defined: set[str] = set()
    for blob in list(blobs.values()) + [runtime]:
        found, _ = _dynamic_symbols(blob)
        defined |= found
    wanted: set[str] = set()
    for blob in blobs.values():
        wanted |= {
            symbol
            for symbol in undefined_required(blob)
            if symbol.startswith(CXX_PREFIXES)
        }
    return sorted(wanted - defined)


def ndk_copy(ndk: str) -> Path | None:
    if not ndk:
        return None
    root = Path(ndk)
    for pattern in (
        "toolchains/llvm/prebuilt/*/sysroot/usr/lib/aarch64-linux-android/" + LIBCXX,
        "toolchains/llvm/prebuilt/*/sysroot/usr/lib/*/" + LIBCXX,
    ):
        for hit in sorted(root.glob(pattern)):
            return hit
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ndk", default="")
    args = parser.parse_args()

    blobs = staged_blobs()
    if not blobs:
        print(f"خطأ: مفيش مكتبات محضّرة في {OUT_DIR}")
        return 1
    needs = consumers(blobs)
    if not needs:
        print(f"  مفيش مكتبة بتطلب {LIBCXX}، مفيش حاجة تتحط")
        return 0
    print(f"  {len(needs)} مكتبة بتطلب {LIBCXX}: " + ", ".join(needs))

    chosen: bytes | None = None
    origin = ""
    try:
        source = LibSource()
        for artifact in ("ffmpeg", "library"):
            source.add_aar(fetch_aar(artifact))
        found = source.resolve(LIBCXX)
    except Exception as error:  # noqa: BLE001 - الشبكة أو الأرشيف
        found = None
        print(f"  تعذّر قراءة نسخة الـAAR: {error}")
    if found is not None:
        name, blob = found
        align = elf_min_load_align(blob)
        problems = elf_layout_problems(blob)
        missing = missing_symbols(blobs, blob)
        if align >= 0x4000 and not problems and not missing:
            chosen = blob
            origin = f"نسخة الـAAR ({name}, {len(blob):,} بايت, p_align=0x{align:x})"
        else:
            print(
                f"  نسخة الـAAR مرفوضة: p_align=0x{align:x}، مشاكل تخطيط="
                f"{len(problems)}، رموز ناقصة={len(missing)}"
            )

    if chosen is None:
        path = ndk_copy(args.ndk)
        if path is None:
            print("خطأ: مفيش نسخة من الـNDK أصلًا، ومفيش نسخة مقبولة من الـAAR")
            return 1
        chosen = path.read_bytes()
        align = elf_min_load_align(chosen)
        if align < 0x4000:
            print(f"خطأ: نسخة الـNDK كمان مش متوافقة (p_align=0x{align:x})")
            return 1
        missing = missing_symbols(blobs, chosen)
        if missing:
            for symbol in missing[:10]:
                print(f"خطأ: نسخة الـNDK مش بتعرّف {symbol}")
            return 1
        origin = f"نسخة الـNDK ({path}, {len(chosen):,} بايت, p_align=0x{align:x})"

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / LIBCXX).write_bytes(chosen)
    # manifest.txt بيتحدّث كمان: هو المصدر الوحيد اللي فحص الدمج وفحص الحزمة
    # بيقروا منه، فلو libc++ اتضاف بعده ومش مكتوب فيه، الفحص بيبقى ناقص.
    manifest = OUT_DIR.parent / "manifest.txt"
    names = []
    if manifest.is_file():
        names = [line.strip() for line in manifest.read_text(encoding="utf-8").splitlines()]
        names = [name for name in names if name]
    if LIBCXX not in names:
        names.append(LIBCXX)
        manifest.write_text("\n".join(sorted(names)) + "\n", encoding="utf-8")
        print(f"  manifest: {manifest} ({len(names)} اسم)")
    print(f"  اتحطّت {origin}")
    print(f"  المخرج: {OUT_DIR / LIBCXX}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
