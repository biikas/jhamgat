/// The Jhamgat Trek: Mela Match levels along the Everest Base Camp trail. Each stop is five levels.
const trekStops = <(String, int, String?)>[
  ('Kathmandu', 1, null),
  ('Lukla', 6, null),
  ('Namche Bazaar', 11, 'Glacier avatar frame'),
  ('Tengboche', 16, 'Walnut chess board'),
  ('Dingboche', 21, null),
  ('Lobuche', 26, 'Midnight card back'),
  ('Gorak Shep', 31, null),
  ('Everest Base Camp', 36, 'Summit avatar frame'),
  ('Kala Patthar', 41, 'Summit name style'),
];
const trekMaxLevel = 45;

int stopIndex(int level) {
  var k = 0;
  for (var i = 0; i < trekStops.length; i++) {
    if (level >= trekStops[i].$2) k = i;
  }
  return k;
}

String stopName(int level) => trekStops[stopIndex(level)].$1;
