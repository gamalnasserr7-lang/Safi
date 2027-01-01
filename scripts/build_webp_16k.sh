#!/usr/bin/env bash
# بيبني libwebp وlibwebpmux وlibsharpyuv لـarm64 متوافقين مع صفحات 16 ك.ب.
#
# ليه: الـAAR بتاع youtubedl-android بيشحن المكتبات التلاتة دي بـp_align
# 0x1000 (4 ك.ب)، وأندرويد 15 على أجهزة بصفحات 16 ك.ب بيرفض تحميلها، وبالتالي
# libavcodec كله بيقف: القص والدمج والترجمة. المشكلة دي مفتوحة عند upstream
# (yausername/youtubedl-android #365) من 2026-09-12.
#
# المخرج: android/android/.webp-16k/{libwebp,libwebpmux,libsharpyuv}.so
# وسكربت التحضير بيستعملهم بدل نسخ الـAAR.
#
# المجلد مقصود بره app/build: `flutter clean` و`gradle clean` بيمسحوا app/build
# كله، والمكتبات دي بتتبني قبلهم، فكان ممكن تختفي في نص الـrun ويرجع التحضير
# بصمت لنسخ الـAAR (4 ك.ب) — وده بالظبط اللي الفحص المانع بيمسكه، بس الأفضل
# مايخليهوش يحصل أصلًا.
#
# الاستخدام:
#   bash scripts/build_webp_16k.sh              # يبني دايمًا
#   bash scripts/build_webp_16k.sh --if-missing # يبني بس لو المخرج مش موجود
#
# مهم: أي ترقية للـAAR معناها مراجعة النسخ دي من جديد (نفس الأسماء ونفس
# الرموز اللي libavcodec بيطلبها). الفحص في stage_ffmpeg_jnilibs.py بيمسك أي
# نقص في الرموز.
set -euo pipefail

VERSION="${WEBP_VERSION:-1.6.0}"
# بصمة الملف اللي بيتنزّل من الرابط الرسمي. اتحسبت من تنزيلين متطابقين
# (cmp) للرابط ده بالظبط؛ أي تغيير في البايتات بيوقف البناء بدل ما يدخل كود
# مش متحقق منه في التطبيق.
SHA256="${WEBP_SHA256:-e4ab7009bf0629fd11982d4c2aa83964cf244cffba7347ecd39019a9e38c4564}"
# cmake_language(DEFER) محتاج 3.19، وCMAKE_PROJECT_TOP_LEVEL_INCLUDES محتاج
# 3.24. النسخة اللي بتيجي مع الـSDK هي 3.22.1: معاها المتغيّر بيتجاهل بصمت،
# والنتيجة مكتبات مرقّمة والفحص بيفشل في الآخر بلا سبب واضح. فبنتحقق الأول.
CMAKE_MIN="3.24"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/android/android/.webp-16k"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

IF_MISSING=0
for arg in "$@"; do
  case "$arg" in
    --if-missing) IF_MISSING=1 ;;
    *) echo "وسيط مش معروف: $arg" >&2; exit 2 ;;
  esac
done
if [ "$IF_MISSING" = 1 ]; then
  have=0
  for name in libwebp.so libwebpmux.so libsharpyuv.so; do
    [ -s "$OUT/$name" ] && have=$((have + 1))
  done
  if [ "$have" = 3 ]; then
    echo "WebP 16 KB موجود في $OUT (من الكاش)، مفيش إعادة بناء"
    exit 0
  fi
fi

# ---------------------------------------------------------------- cmake
if ! command -v cmake > /dev/null 2>&1; then
  echo "خطأ: مفيش cmake في PATH" >&2
  exit 1
fi
CMAKE_VERSION_RAW="$(cmake --version | head -1 | awk '{print $3}')"
CMAKE_VERSION="${CMAKE_VERSION_RAW%%-*}"
if [ "$(printf '%s\n%s\n' "$CMAKE_MIN" "$CMAKE_VERSION" | sort -V | head -1)" != "$CMAKE_MIN" ]; then
  echo "خطأ: cmake $CMAKE_VERSION_RAW أقدم من $CMAKE_MIN." >&2
  echo "      CMAKE_PROJECT_TOP_LEVEL_INCLUDES بيتجاهل بصمت قبل 3.24،" >&2
  echo "      والمكتبات هتطلع مرقّمة (libwebp.so.7) والتحضير هيفشل." >&2
  exit 1
fi
echo "cmake $CMAKE_VERSION_RAW"

# ------------------------------------------------------------------ NDK
NDK="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-}}"
if [ -z "$NDK" ]; then
  SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
  NDK="$(ls -d "$SDK"/ndk/* 2>/dev/null | sort -V | tail -1 || true)"
fi
if [ -z "$NDK" ] || [ ! -d "$NDK" ]; then
  echo "خطأ: مفيش NDK. عيّن ANDROID_NDK_HOME." >&2
  exit 1
fi
# NDK r28+ بيعمل 16 ك.ب افتراضيًا، وبنمرّر الفلاجز صريحة برضه عشان النسخة
# اللي تتبني ماتعتمدش على الافتراضي.
TOOLCHAIN="$NDK/build/cmake/android.toolchain.cmake"
if [ ! -f "$TOOLCHAIN" ]; then
  echo "خطأ: مفيش android.toolchain.cmake في $NDK" >&2
  exit 1
fi
NDK_REV="$(sed -n 's/^Pkg.Revision *= *//p' "$NDK/source.properties" 2>/dev/null | head -1)"
echo "NDK: $NDK (${NDK_REV:-نسخة غير معروفة})"

# --------------------------------------------------------------- المصدر
URL="https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-$VERSION.tar.gz"
echo "WebP $VERSION من $URL"
curl -fsSL --retry 3 "$URL" -o "$WORK/webp.tar.gz"
GOT="$(sha256sum "$WORK/webp.tar.gz" | cut -d' ' -f1)"
if [ "$GOT" != "$SHA256" ]; then
  echo "خطأ: بصمة WebP مش مطابقة." >&2
  echo "  متوقع: $SHA256" >&2
  echo "  وصل:   $GOT" >&2
  exit 1
fi
echo "  sha256 مطابقة: $GOT"
tar -xzf "$WORK/webp.tar.gz" -C "$WORK"
SRC="$WORK/libwebp-$VERSION"
[ -d "$SRC" ] || { echo "خطأ: المصدر مش موجود بعد فك الضغط" >&2; exit 1; }

# 16 ك.ب للصفحة، وكل المكتبات مشتركة. بدون أدوات سطر الأوامر ولا أمثلة.
#
# -Wl,-rpath,$ORIGIN مش تجميل: النسخ المبنية هنا كانت بتطلع من غير أي وسم
# مسار (لا DT_RUNPATH ولا DT_RPATH)، والنسخة القديمة من AAR كانت شايلة مسار
# Termux. على جهاز حقيقي، libwebpmux مالقاش libsharpyuv جنبه وقال
# "library libsharpyuv.so not found" والملف في نفس المجلد. علامة $ORIGIN
# مكتوبة بين علامتي اقتباس مفردة جوّه الاقتباس المزدوج عشان توصل للّينكر
# كنص، ماتتمسحش كمتغيّر شل (تبقى فاضية).
#
# وكل مكتبة في المخرَج لازم تخرج بنفس الوسم ده: الفحص في
# stage_ffmpeg_jnilibs.py بيفشل البناء لو أي مكتبة مالهاش مسار أو مسارها
# مش $ORIGIN.
# WEBP_BUILD_LIBWEBPMUX هي مكتبة الـmux (محتاجينها)، وWEBP_BUILD_WEBPMUX هي
# أداة سطر الأوامر (مش محتاجينها) — الاسمين قريبين وخلطهم بيسيب مكتبة ناقصة.
cmake -S "$SRC" -B "$WORK/build" \
  -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" \
  -DCMAKE_PROJECT_TOP_LEVEL_INCLUDES="$ROOT/scripts/webp_strip_versions.cmake" \
  -DANDROID_ABI=arm64-v8a \
  -DANDROID_PLATFORM=android-21 \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=ON \
  -DWEBP_BUILD_LIBWEBPMUX=ON \
  -DWEBP_BUILD_ANIM_UTILS=OFF \
  -DWEBP_BUILD_CWEBP=OFF \
  -DWEBP_BUILD_DWEBP=OFF \
  -DWEBP_BUILD_GIF2WEBP=OFF \
  -DWEBP_BUILD_IMG2WEBP=OFF \
  -DWEBP_BUILD_VWEBP=OFF \
  -DWEBP_BUILD_WEBPINFO=OFF \
  -DWEBP_BUILD_WEBPMUX=OFF \
  -DWEBP_BUILD_EXTRAS=OFF \
  -DCMAKE_SHARED_LINKER_FLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -Wl,-rpath,\$ORIGIN" \
  -DCMAKE_MODULE_LINKER_FLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -Wl,-rpath,\$ORIGIN" \
  -DCMAKE_EXE_LINKER_FLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -Wl,-rpath,\$ORIGIN"

# `libwebpmux` مش `webpmux`: التاني أداة سطر الأوامر ومابيتولدش مع
# WEBP_BUILD_WEBPMUX=OFF، فطلب تارجت مش موجود بيفشل البناء كله.
cmake --build "$WORK/build" --target webp sharpyuv libwebpmux -j"$(nproc)"

mkdir -p "$OUT"
for name in libwebp.so libsharpyuv.so libwebpmux.so; do
  found="$(find "$WORK/build" -name "$name" -type f | head -1)"
  if [ -z "$found" ]; then
    # مفيش تصحيح صامت: لو الملف طلع مرقّع (libwebpmux.so.7.x.y) يبقى الهوك
    # مامسكش التارجت. ده انحراف في السكربت لازم يبان في CI، مش حاجة تتصلّح
    # في نص الطريق وتخبّي السبب. بنطبع اللي موجود فعلًا عشان يتشخص من اللوج.
    echo "خطأ: $name ماتبناش بالاسم البسيط." >&2
    echo "      cmake $CMAKE_VERSION_RAW، WebP $VERSION، الهوك:" >&2
    echo "      $ROOT/scripts/webp_strip_versions.cmake" >&2
    echo "      كل ملف .so* في مجلد البناء ومخرج التحضير، ومعاه DT_SONAME:" >&2
    python3 - "$WORK/build" "$OUT" "$ROOT" <<'WEBPDIAG'
import pathlib, sys
sys.path.insert(0, sys.argv[3] + "/scripts")
from stage_ffmpeg_jnilibs import elf_soname
for root in sys.argv[1:3]:
    base = pathlib.Path(root)
    if not base.is_dir():
        continue
    for path in sorted(base.rglob("*.so*")):
        if not path.is_file():
            continue
        try:
            soname = elf_soname(path.read_bytes()) or "-"
        except Exception:
            soname = "?"
        print(f"        {path}  DT_SONAME={soname}")
WEBPDIAG
    echo "      سطور التارجتس من CMakeLists اللي اتفك:" >&2
    grep -nE "add_library\((webp|libwebpmux|sharpyuv|webpdemux|webpdecoder)\b|OUTPUT_NAME|set_version\(|SOVERSION" "$SRC/CMakeLists.txt" >&2 || true
    exit 1
  fi
  cp "$found" "$OUT/$name"
done

for name in libwebp.so libwebpmux.so libsharpyuv.so; do
  [ -s "$OUT/$name" ] || { echo "خطأ: $OUT/$name مش موجود" >&2; exit 1; }
  echo "  $name  $(stat -c%s "$OUT/$name") بايت"
done

# التحقق النهائي على الملفات اللي هتتشحن: اسم بسيط، DT_SONAME بسيط، كل
# DT_NEEDED بين مكتبات WebP باسم بسيط، وp_align 0x4000 على الأقل.
python3 - "$OUT" "$ROOT" <<'PY'
import pathlib, sys
out = pathlib.Path(sys.argv[1])
sys.path.insert(0, sys.argv[2] + "/scripts")
from stage_ffmpeg_jnilibs import elf_min_load_align, elf_needed, elf_soname

plain = {"libwebp.so", "libwebpmux.so", "libsharpyuv.so"}
problems = []
versioned = [p.name for p in out.iterdir() if ".so." in p.name]
for name in sorted(plain):
    path = out / name
    if not path.is_file():
        problems.append(name + " مش موجود")
        continue
    blob = path.read_bytes()
    soname = elf_soname(blob)
    if soname != name:
        problems.append(f"{name}: DT_SONAME={soname!r} مش {name!r}")
    align = elf_min_load_align(blob)
    if align < 0x4000:
        problems.append(f"{name}: p_align=0x{align:x}")
    needed = elf_needed(blob)
    for entry in needed:
        if entry.startswith(("libwebp", "libsharpyuv")) and entry not in plain:
            problems.append(f"{name}: DT_NEEDED={entry!r} مرقّم")
    # المكتبات التلاتة بتطلب بعضها جوه بعض: libwebpmux -> libwebp و
    # libwebp -> libsharpyuv. لو المرجع ده مش موجود بالاسم البسيط، يبقى
    # الملف اللي بيتشحن مش هو اللي اتبنى.
    if name == "libwebpmux.so" and "libwebp.so" not in needed:
        problems.append("libwebpmux.so: مش بيطلب libwebp.so")
    if name == "libwebp.so" and "libsharpyuv.so" not in needed:
        problems.append("libwebp.so: مش بيطلب libsharpyuv.so")
if versioned:
    problems.append("ملفات مرقّمة في المخرج: " + ", ".join(sorted(versioned)))
if problems:
    for problem in problems:
        print("خطأ: " + problem)
    sys.exit(1)
print("  كل مكتبات WebP: اسم بسيط، DT_SONAME بسيط، DT_NEEDED بسيط، p_align 0x4000")
PY
echo "WebP جاهز في $OUT"
