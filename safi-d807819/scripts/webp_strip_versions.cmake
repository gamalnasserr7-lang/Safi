# بيشيل VERSION وSOVERSION من مكتبات WebP عشان تطلع بأسماء غير مرقّمة
# (libwebp.so بدل libwebp.so.7) وDT_SONAME يبقى الاسم البسيط.
#
# ليه: سكربت التحضير بيعيد تسمية المكتبات المرقّمة لأسماء يقبلها AGP ويصلّح
# DT_NEEDED وDT_SONAME جواها. لو المكتبة خرجت من البناء باسم بسيط من الأول،
# مفيش حاجة تتصحّح — والملف اللي بيتشحن هو نفسه اللي اتبنى.
#
# أسماء التارجتس في libwebp مش زي أسماء الملفات: مكتبة الـmux اسمها
# `libwebpmux` (والملف بيطلع libwebpmux.so بفضل OUTPUT_NAME webpmux)،
# وأداة سطر الأوامر اسمها `webpmux` وهي مش مكتبة فمابنلمسهاش. لو التارجت
# ماتعرّفش هنا، المكتبة بتطلع مرقّمة والسكربت بيحوّل للخطة البديلة (تصحيح
# الاسم في مكانه) — بس ده استثناء مسجّل، مش الوضع الطبيعي.
#
# بيشتغل كـ CMAKE_PROJECT_TOP_LEVEL_INCLUDES، والنداء مؤجّل لحد ما كل
# التارجتس تكون معرّفة (cmake_language(DEFER) محتاج CMake 3.19، والمتغيّر
# نفسه محتاج 3.24 — والسكربت بيتأكد من النسخة قبل ما يشغّل cmake).
set(SAFI_WEBP_TARGETS webp libwebpmux webpmux sharpyuv webpdecoder webpdemux)

message(STATUS "safi: webp strip-versions hook loaded (cmake ${CMAKE_VERSION})")

function(safi_strip_webp_versions)
  set(stripped 0)
  foreach(target ${SAFI_WEBP_TARGETS})
    if(TARGET ${target})
      get_target_property(kind ${target} TYPE)
      if(kind MATCHES "LIBRARY")
        set_target_properties(${target} PROPERTIES VERSION "" SOVERSION "")
        message(STATUS "safi: stripped VERSION/SOVERSION from '${target}' (${kind})")
        math(EXPR stripped "${stripped} + 1")
      else()
        message(STATUS "safi: '${target}' is ${kind}, not a library - left alone")
      endif()
    endif()
  endforeach()
  if(stripped EQUAL 0)
    message(FATAL_ERROR
      "safi: no WebP library target was found to strip; the unversioned "
      "SONAME would be missing. Targets seen: ${SAFI_WEBP_TARGETS}")
  endif()
  message(STATUS "safi: ${stripped} WebP library target(s) stripped of VERSION/SOVERSION")
endfunction()

if(NOT COMMAND cmake_language)
  message(FATAL_ERROR "safi: cmake_language(DEFER) needs CMake 3.19 or newer")
endif()
cmake_language(DEFER CALL safi_strip_webp_versions)
