import 'package:material_ui/material_ui.dart';

import '../services/browser_sites.dart';
import '../theme/app_theme.dart';

/// صف المواقع: كل شريحة بتفتح موقعها في المتصفح الداخلي، وآخر شريحة «المزيد».
///
/// الأسماء والعناوين من جدول واحد في `browser_sites.dart`، فالشريحة واللي
/// بتفتحه مايقدروش يتفرّقوا.
///
/// الشكل الجديد: شرائح زجاجية بنقطة لون الموقع بدل دواير كبيرة.
class SiteRow extends StatelessWidget {
  const SiteRow({super.key, required this.onOpen, required this.onMore});

  final ValueChanged<String> onOpen;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: browserSites.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final isMore = index == browserSites.length;
          final site = isMore ? null : browserSites[index];
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => isMore ? onMore() : onOpen(site!.url),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isMore ? SafiColors.gold.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(SafiRadius.chip),
                border: Border.all(
                  color: isMore ? SafiColors.gold.withValues(alpha: 0.42) : SafiColors.edge,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isMore ? SafiColors.gold : site!.color,
                      shape: BoxShape.circle,
                      border: isMore ? null : Border.all(color: const Color(0x33FFFFFF)),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    isMore ? moreChipLabel : site!.name,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isMore ? SafiColors.gold : SafiColors.text,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
