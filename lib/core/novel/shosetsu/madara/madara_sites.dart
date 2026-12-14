// Novel sites built on the Madara WordPress theme.
// Copied from ~/ios_apps/shosetsu_sources (a Dart port of Shosetsu's
// Lua extensions: https://gitlab.com/shosetsuorg/extensions, GPL-3.0).
//
// Only the sources that answered a live check on 2026-12-10 are kept.
// WuxiaWorld.Site (moved off Madara), Foxaholic and NovelNice (Cloudflare)
// were left out.

import 'madara_source.dart';

const _icons = 'https://gitlab.com/shosetsuorg/extensions/-/raw/dev/icons';

/// ar — ArNovel (Shosetsu id 4500)
final arNovel = MadaraSource(
  const MadaraConfig(
    id: 4500,
    name: 'ArNovel',
    baseUrl: 'https://ar-no.com',
    imageUrl: '$_icons/ArNovel.png',
    language: 'ar',
    novelListingUrlPath: 'novels',
    shrinkUrlNovel: 'novel',
    latestNovelSel: 'div.page-listing-item',
    searchHasOper: true,
    customStyle: 'body { direction: rtl; }',
    genres: [
      MadaraGenre('أكشن', '%d8%a3%d9%83%d8%b4%d9%86'),
      MadaraGenre('إتشي', '%d8%a5%d8%aa%d8%b4%d9%8a'),
      MadaraGenre('بالغ', '%d8%a8%d8%a7%d9%84%d8%ba'),
      MadaraGenre('تاريخي', '%d8%aa%d8%a7%d8%b1%d9%8a%d8%ae%d9%8a'),
      MadaraGenre('تراجدي', '%d8%aa%d8%b1%d8%a7%d8%ac%d8%af%d9%8a'),
      MadaraGenre('جوسي', '%d8%ac%d9%88%d8%b3%d9%8a'),
      MadaraGenre('حريم', '%d8%ad%d8%b1%d9%8a%d9%85'),
      MadaraGenre(
        'حياة مدرسية',
        '%d8%ad%d9%8a%d8%a7%d8%a9-%d9%85%d8%af%d8%b1%d8%b3%d9%8a%d8%a9',
      ),
      MadaraGenre(
        'خارق لطبيعية',
        '%d8%ae%d8%a7%d8%b1%d9%82-%d9%84%d8%b7%d8%a8%d9%8a%d8%b9%d9%8a%d8%a9',
      ),
      MadaraGenre('خيال', '%d8%ae%d9%8a%d8%a7%d9%84'),
      MadaraGenre(
        'خيال علمي',
        '%d8%ae%d9%8a%d8%a7%d9%84-%d8%b9%d9%84%d9%85%d9%8a',
      ),
      MadaraGenre('دراما', '%d8%af%d8%b1%d8%a7%d9%85%d8%a7'),
      MadaraGenre('راشد', '%d8%b1%d8%a7%d8%b4%d8%af'),
      MadaraGenre('رعب', '%d8%b1%d8%b9%d8%a8'),
      MadaraGenre('رومنسي', '%d8%b1%d9%88%d9%85%d9%86%d8%b3%d9%8a'),
      MadaraGenre('رياضي', '%d8%b1%d9%8a%d8%a7%d8%b6%d9%8a'),
      MadaraGenre('سينين', '%d8%b3%d9%8a%d9%86%d9%8a%d9%86'),
      MadaraGenre(
        'شريحة من الحياة',
        '%d8%b4%d8%b1%d9%8a%d8%ad%d8%a9-%d9%85%d9%86-%d8%a7%d9%84%d8%ad%d9%8a%d8%a7%d8%a9',
      ),
      MadaraGenre('شوجو', '%d8%b4%d9%88%d8%ac%d9%88'),
      MadaraGenre('شونين', '%d8%b4%d9%88%d9%86%d9%8a%d9%86'),
      MadaraGenre('غموض', '%d8%ba%d9%85%d9%88%d8%b6'),
      MadaraGenre('فنون قتال', '%d9%81%d9%86%d9%88%d9%86-%d9%82%d8%aa%d8%a7%d9%84'),
      MadaraGenre('كوميديا', '%d9%83%d9%88%d9%85%d9%8a%d8%af%d9%8a%d8%a7'),
      MadaraGenre('مغامرات', '%d9%85%d8%ba%d8%a7%d9%85%d8%b1%d8%a7%d8%aa'),
      MadaraGenre('منتهية', '%d9%85%d9%86%d8%aa%d9%87%d9%8a%d8%a9'),
      MadaraGenre('ميكا', '%d9%85%d9%8a%d9%83%d8%a7'),
      MadaraGenre('نفسي', '%d9%86%d9%81%d8%b3%d9%8a'),
      MadaraGenre('منتهية', 'complete'),
      MadaraGenre('مستمرة', 'on-going'),
      MadaraGenre('تم إلغاءها', 'canceled'),
      MadaraGenre('متوقفة', 'on-hold'),
    ],
  ),
);

/// en — Light Novel Heaven (Shosetsu id 2925)
final lightNovelHeaven = MadaraSource(
  MadaraConfig(
    id: 2925,
    name: 'Light Novel Heaven',
    baseUrl: 'https://lightnovelheaven.com',
    imageUrl: '$_icons/LightNovelHeaven.png',
    language: 'en',
    novelListingUrlPath: 'novel-list',
    shrinkUrlNovel: 'series',
    // Slugs from the site's search form (2026-12-10); the label is derived
    // from the slug ('martial-arts' -> 'Martial Arts').
    genres: [
      for (final slug in [
        'action', 'adult', 'adventure', 'comedy', 'crossdressing', 'drama',
        'ecchi', 'fantasy', 'female-protagonist', 'gender-bender', 'harem',
        'historical', 'horror', 'josei', 'martial-arts', 'mature', 'mecha',
        'mystery', 'psychological', 'romance', 'school-life', 'sci-fi',
        'seinen', 'shoujo', 'shounen', 'shounen-ai', 'slice-of-life', 'smut',
        'sports', 'supernatural', 'tragedy', 'wuxia', 'xianxia', 'xuanhuan',
        'yaoi', 'yuri',
      ])
        MadaraGenre(
          slug
              .split('-')
              .map((w) => w[0].toUpperCase() + w.substring(1))
              .join(' '),
          slug,
        ),
    ],
  ),
);
