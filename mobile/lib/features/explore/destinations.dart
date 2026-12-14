import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Where-to-go ideas that follow the person's location: the nearest Nepali town or city we know, with its
/// famous sights, fun things to do and nature spots. Works offline (no reverse-geocoding cost); each idea opens a
/// plain Google Maps search, so none of them uses an AI answer.
class Spot {
  const Spot(this.title, this.sub, this.query, this.kind, this.icon, {this.photo});
  final String title, sub, query;

  /// Wikipedia topic for the card photo, when the search words aren't a place name ("park").
  final String? photo;

  String get photoTopic => photo ?? '$query Nepal';

  /// Famous, Fun or Nature: drives the tag and colour on the card.
  final String kind;
  final IconData icon;

  Color get color => switch (kind) {
        'Famous' => const Color(0xFFFF7A1A),
        'Fun' => const Color(0xFFE6399B),
        _ => const Color(0xFF0A8F78),
      };

  List<Color> get gradient => switch (kind) {
        'Famous' => const [Color(0xFFFF9F43), Color(0xFFFF5E62)],
        'Fun' => const [Color(0xFFE6399B), Color(0xFF7A5AF8)],
        _ => const [Color(0xFF14C79A), Color(0xFF2F6BFF)],
      };
}

class Area {
  const Area(this.name, this.lat, this.lng, this.spots);
  final String name;
  final double lat, lng;
  final List<Spot> spots;
}

const _temple = Icons.temple_hindu_rounded;
const _stupa = Icons.temple_buddhist_rounded;
const _view = Icons.landscape_rounded;
const _lake = Icons.kayaking_rounded;
const _park = Icons.park_rounded;
const _walk = Icons.directions_walk_rounded;
const _fun = Icons.celebration_rounded;
const _food = Icons.ramen_dining_rounded;
const _museum = Icons.museum_rounded;
const _wild = Icons.pets_rounded;

const areas = <Area>[
  Area('Kathmandu', 27.7172, 85.3240, [
    Spot('Swayambhunath', 'The Monkey Temple, views over the valley', 'Swayambhunath Stupa', 'Famous', _stupa),
    Spot('Boudhanath at dusk', 'Walk the kora, rooftop cafés', 'Boudhanath Stupa', 'Famous', _stupa),
    Spot('Garden of Dreams', 'Quiet neoclassical garden in Thamel', 'Garden of Dreams Kathmandu', 'Nature', _park),
    Spot('Thamel night out', 'Live music, rooftops, late food', 'live music bar Thamel', 'Fun', _fun),
    Spot('Chandragiri cable car', 'Ride up for Himalayan views', 'Chandragiri Hills cable car', 'Nature', _view),
    Spot('Kathmandu Durbar Square', 'Basantapur, Kumari Ghar', 'Kathmandu Durbar Square', 'Famous', _temple),
    Spot('Pashupatinath', 'Nepal\'s holiest Shiva temple', 'Pashupatinath Temple', 'Famous', _temple),
    Spot('Shivapuri hike', 'Forest trail to Nagi Gumba', 'Shivapuri Nagarjun National Park', 'Nature', _walk),
  ]),
  Area('Lalitpur', 27.6644, 85.3188, [
    Spot('Patan Durbar Square', 'Courtyards, museum, Newari craft', 'Patan Durbar Square', 'Famous', _temple),
    Spot('Golden Temple', 'Hiranya Varna Mahavihar', 'Golden Temple Patan', 'Famous', _stupa),
    Spot('Jhamsikhel cafés', 'Brunch and dinner street', 'restaurant Jhamsikhel', 'Fun', _food),
    Spot('Godawari gardens', 'Botanical garden at the valley edge', 'National Botanical Garden Godawari', 'Nature', _park),
    Spot('Central Zoo', 'Jawalakhel, good for a family day', 'Central Zoo Jawalakhel', 'Fun', _wild),
    Spot('Bungamati village', 'Old Newari village and woodcarvers', 'Bungamati', 'Famous', _walk),
  ]),
  Area('Bhaktapur', 27.6710, 85.4298, [
    Spot('Bhaktapur Durbar Square', 'Nyatapola, pottery square, juju dhau', 'Bhaktapur Durbar Square', 'Famous', _temple),
    Spot('Nagarkot sunrise', 'Himalayan panorama at dawn', 'Nagarkot View Tower', 'Nature', _view),
    Spot('Changu Narayan', 'Oldest temple in the valley', 'Changu Narayan Temple', 'Famous', _temple),
    Spot('Juju dhau tasting', 'King curd in clay pots', 'juju dhau Bhaktapur', 'Fun', _food),
    Spot('Suryavinayak', 'Forest temple and city view', 'Suryavinayak Temple', 'Nature', _park),
  ]),
  Area('Dhulikhel', 27.6211, 85.5561, [
    Spot('Namobuddha', 'Monastery on a ridge', 'Namo Buddha Monastery', 'Famous', _stupa),
    Spot('Dhulikhel viewpoint', 'Mountain views from Shanti Ban', 'Dhulikhel Shanti Ban Buddha', 'Nature', _view),
    Spot('Panauti old town', 'Riverside temples and lanes', 'Panauti', 'Famous', _temple),
    Spot('Kavre resorts', 'A night out of the city', 'resort Dhulikhel', 'Fun', _fun),
  ]),
  Area('Pokhara', 28.2096, 83.9856, [
    Spot('Boat on Phewa Lake', 'Row to Tal Barahi temple', 'Phewa Lake boating', 'Nature', _lake),
    Spot('Sarangkot sunrise', 'Annapurna and Machhapuchhre at dawn', 'Sarangkot viewpoint', 'Nature', _view),
    Spot('Paragliding', 'Fly over the lake from Sarangkot', 'paragliding Pokhara', 'Fun', _fun),
    Spot('World Peace Pagoda', 'White stupa above the lake', 'World Peace Pagoda Pokhara', 'Famous', _stupa),
    Spot('Lakeside evening', 'Live music and lake views', 'live music Lakeside Pokhara', 'Fun', _food),
    Spot('Davis Falls & Gupteshwor', 'Waterfall and the cave below', 'Gupteshwor Mahadev Cave', 'Famous', _walk),
    Spot('Mountain Museum', 'The story of the Himalaya', 'International Mountain Museum', 'Famous', _museum),
    Spot('Begnas Lake', 'The quieter lake, fresh fish', 'Begnas Lake', 'Nature', _lake),
  ]),
  Area('Bandipur', 27.9381, 84.4069, [
    Spot('Bandipur bazaar', 'Car-free Newari hill town', 'Bandipur Bazaar', 'Famous', _walk),
    Spot('Thani Mai viewpoint', 'Sunrise over the Himalaya', 'Thani Mai Temple Bandipur', 'Nature', _view),
    Spot('Siddha Gufa', 'One of Nepal\'s biggest caves', 'Siddha Gufa', 'Fun', _walk),
  ]),
  Area('Gorkha', 28.0000, 84.6333, [
    Spot('Gorkha Durbar', 'Birthplace of modern Nepal', 'Gorkha Durbar', 'Famous', _temple),
    Spot('Manakamana cable car', 'Ride up to the wish-granting temple', 'Manakamana Cable Car', 'Fun', _view),
  ]),
  Area('Chitwan', 27.5817, 84.4970, [
    Spot('Jungle safari', 'Rhinos in Chitwan National Park', 'Chitwan National Park jungle safari', 'Nature', _wild),
    Spot('Sauraha riverside sunset', 'Rapti river at golden hour', 'Sauraha riverside', 'Nature', _view),
    Spot('Tharu cultural show', 'Stick dance in the evening', 'Tharu cultural dance Sauraha', 'Fun', _fun),
    Spot('Canoe on the Rapti', 'Crocodiles and birds', 'canoeing Rapti River Sauraha', 'Fun', _lake),
    Spot('Bis Hajar Tal', 'Wetland of twenty thousand lakes', 'Bis Hajari Tal', 'Nature', _lake),
  ]),
  Area('Bharatpur', 27.6766, 84.4304, [
    Spot('Chitwan National Park', 'Safari, 20 minutes away', 'Chitwan National Park', 'Nature', _wild),
    Spot('Narayani riverside', 'Sunset at Narayangadh', 'Narayani River Narayangadh', 'Nature', _view),
    Spot('Devghat', 'Holy confluence and temples', 'Devghat Dham', 'Famous', _temple),
    Spot('Food in Narayangadh', 'Fish and thakali by the river', 'restaurant Narayangadh', 'Fun', _food),
  ]),
  Area('Lumbini', 27.4833, 83.2767, [
    Spot('Maya Devi Temple', 'Birthplace of the Buddha', 'Maya Devi Temple Lumbini', 'Famous', _stupa),
    Spot('Monastic Zone', 'Monasteries from around the world', 'Lumbini Monastic Zone', 'Famous', _stupa),
    Spot('World Peace Pagoda', 'Japanese pagoda in the gardens', 'World Peace Pagoda Lumbini', 'Nature', _park),
  ]),
  Area('Butwal', 27.7006, 83.4483, [
    Spot('Lumbini day trip', 'Birthplace of the Buddha, 40 km', 'Maya Devi Temple Lumbini', 'Famous', _stupa),
    Spot('Tansen, Palpa', 'Hill town with Rani Mahal', 'Rani Mahal Palpa', 'Famous', _temple),
    Spot('Siddhababa', 'Temple at the hill gate', 'Siddhababa Temple Butwal', 'Famous', _temple),
    Spot('Food in Butwal', 'Popular restaurants in town', 'restaurant Butwal', 'Fun', _food),
  ]),
  Area('Bhairahawa', 27.5047, 83.4500, [
    Spot('Lumbini', 'Birthplace of the Buddha', 'Maya Devi Temple Lumbini', 'Famous', _stupa),
    Spot('Things to do', 'Popular places in Siddharthanagar', 'tourist attraction Siddharthanagar', 'Fun', _fun),
  ]),
  Area('Janakpur', 26.7288, 85.9263, [
    Spot('Janaki Mandir', 'The white marble temple of Sita', 'Janaki Mandir', 'Famous', _temple),
    Spot('Ram Mandir', 'Old pagoda temple', 'Ram Mandir Janakpur', 'Famous', _temple),
    Spot('Ganga Sagar', 'Sacred pond, evening aarti', 'Ganga Sagar Janakpur', 'Nature', _lake),
    Spot('Mithila art', 'Janakpur Women\'s Art Centre', 'Janakpur Women\'s Development Center', 'Fun', _museum),
  ]),
  Area('Birgunj', 27.0104, 84.8770, [
    Spot('Things to do', 'Popular places in Birgunj', 'tourist attraction Birgunj', 'Famous', _temple),
    Spot('Parks', 'Green space in the city', 'park Birgunj', 'Nature', _park),
    Spot('Food in Birgunj', 'Popular restaurants', 'restaurant Birgunj', 'Fun', _food),
  ]),
  Area('Hetauda', 27.4284, 85.0322, [
    Spot('Things to do', 'Popular places around Hetauda', 'tourist attraction Hetauda', 'Famous', _temple),
    Spot('Daman viewpoint', 'Widest Himalayan view in Nepal', 'Daman View Tower', 'Nature', _view),
  ]),
  Area('Biratnagar', 26.4525, 87.2718, [
    Spot('Koshi Tappu', 'Wetland birds and wild buffalo', 'Koshi Tappu Wildlife Reserve', 'Nature', _wild),
    Spot('Things to do', 'Popular places in Biratnagar', 'tourist attraction Biratnagar', 'Famous', _temple),
    Spot('Food in Biratnagar', 'Popular restaurants', 'restaurant Biratnagar', 'Fun', _food),
  ]),
  Area('Itahari', 26.6646, 87.2718, [
    Spot('Bhedetar', 'Hill viewpoint above Dharan', 'Bhedetar View Tower', 'Nature', _view),
    Spot('Koshi Tappu', 'Wetland birds and wild buffalo', 'Koshi Tappu Wildlife Reserve', 'Nature', _wild),
    Spot('Food in Itahari', 'Popular restaurants', 'restaurant Itahari', 'Fun', _food),
  ]),
  Area('Dharan', 26.8065, 87.2846, [
    Spot('Bhedetar', 'Hill viewpoint and cool air', 'Bhedetar View Tower', 'Nature', _view),
    Spot('Budhasubba Temple', 'Bamboo grove temple', 'Budhasubba Temple Dharan', 'Famous', _temple),
    Spot('Dantakali Temple', 'Hilltop temple', 'Dantakali Temple Dharan', 'Famous', _temple),
    Spot('Dharan sekuwa', 'Famous grilled meat', 'sekuwa Dharan', 'Fun', _food),
  ]),
  Area('Ilam', 26.9094, 87.9282, [
    Spot('Ilam tea gardens', 'Rolling green tea estates', 'Ilam Tea Garden', 'Nature', _park),
    Spot('Kanyam', 'Tea garden picnic spot', 'Kanyam Tea Garden', 'Nature', _view),
    Spot('Antu Danda', 'Sunrise over Kanchenjunga', 'Antu Danda', 'Nature', _view),
  ]),
  Area('Nepalgunj', 28.0500, 81.6167, [
    Spot('Bageshwori Temple', 'The city\'s famous temple', 'Bageshwori Temple Nepalgunj', 'Famous', _temple),
    Spot('Bardiya National Park', 'Tigers, a day trip away', 'Bardiya National Park', 'Nature', _wild),
    Spot('Food in Nepalgunj', 'Popular restaurants', 'restaurant Nepalgunj', 'Fun', _food),
  ]),
  Area('Dhangadhi', 28.6833, 80.6000, [
    Spot('Ghodaghodi Tal', 'Lakes and birds', 'Ghodaghodi Lake', 'Nature', _lake),
    Spot('Things to do', 'Popular places in Dhangadhi', 'tourist attraction Dhangadhi', 'Famous', _temple),
    Spot('Food in Dhangadhi', 'Popular restaurants', 'restaurant Dhangadhi', 'Fun', _food),
  ]),
];

/// Anywhere else (or no location): ideas that search around the person.
const anywhere = <Spot>[
  Spot('Famous sights', 'The best-known places near you', 'tourist attraction', 'Famous', _temple, photo: 'Swayambhunath'),
  Spot('Viewpoints', 'Sunsets and mountain views', 'viewpoint', 'Nature', _view, photo: 'Annapurna Base Camp'),
  Spot('Parks & gardens', 'Green space for an afternoon', 'park', 'Nature', _park, photo: 'Garden of Dreams'),
  Spot('Fun with friends', 'Bowling, games, live music', 'entertainment center', 'Fun', _fun, photo: 'Live music'),
  Spot('Museums', 'History and culture', 'museum', 'Famous', _museum, photo: 'Patan Museum'),
];

double _km(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180, dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// The nearest known area within 35 km, or null.
Area? areaNear(double? lat, double? lng) {
  if (lat == null || lng == null) return null;
  Area? best;
  var bestKm = 35.0;
  for (final a in areas) {
    final d = _km(lat, lng, a.lat, a.lng);
    if (d < bestKm) {
      bestKm = d;
      best = a;
    }
  }
  return best;
}
