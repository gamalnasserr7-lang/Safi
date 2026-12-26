import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// نتائج البحث: صورة وعنوان ومدة والقناة، والضغط على أي نتيجة بيدخل على
/// الفحص وشيت الجودة على طول.
class SearchResultsList extends StatelessWidget {
  const SearchResultsList({super.key, required this.results, required this.onPick});

  final List<SearchResult> results;
  final ValueChanged<SearchResult> onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${results.length} نتيجة',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SafiColors.muted),
            ),
          ),
        ),
        for (final result in results)
          _ResultRow(result: result, onTap: () => onPick(result)),
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.result, required this.onTap});

  final SearchResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = result.durationSeconds;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xF017181A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: SafiColors.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 96,
                  height: 54,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        result.thumbnailUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stack) => const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [Color(0xFF2B3A5C), Color(0xFF101521)]),
                          ),
                        ),
                        loadingBuilder: (context, child, progress) =>
                            progress == null ? child : const ColoredBox(color: Color(0xFF1B2030)),
                      ),
                      if (duration != null && duration > 0)
                        Positioned(
                          bottom: 3,
                          left: 3,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xB3000000),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              formatDuration(duration),
                              style: const TextStyle(fontSize: 9, color: Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.35),
                    ),
                    if (result.uploader.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        result.uploader,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10, color: SafiColors.muted),
                      ),
                    ],
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(right: 4, top: 2),
                child: Icon(Icons.chevron_left, size: 16, color: SafiColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
