import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lugar_lang/models/place.dart';
import 'package:lugar_lang/models/place_directory.dart';
import 'package:lugar_lang/services/place_repository.dart';
import 'package:lugar_lang/services/place_search_service.dart';
import 'package:lugar_lang/viewmodels/place_search_view_model.dart';
import 'package:latlong2/latlong.dart';

PlaceDirectory _directory() => PlaceDirectory.fromJson({
      'version': 1,
      'revision': 1,
      'source': 'test',
      'categories': ['College university', 'Restaurant'],
      'places': [
        ['Cebu Institute of Technology', 10.2946, 123.8811, 0],
        ["Larsian BBQ Duljo Branch", 10.2950, 123.8900, 1],
        ['Sugbo Mercado', 10.3290, 123.9050, 1],
        ['Jollibee', 10.3180, 123.9050, 1],
        ['Jollibee Azienda', 10.3000, 123.8900, 1],
      ],
    });

void main() {
  group('PlaceDirectory', () {
    test('matches the start of words, in any order, ignoring case and punctuation', () {
      final d = _directory();
      expect(d.search('cebu tech').map((h) => h.name), ['Cebu Institute of Technology']);
      expect(d.search('TECHNOLOGY institute').map((h) => h.name), ['Cebu Institute of Technology']);
      expect(d.search('bbq').single.category, 'Restaurant');
      // "erc" is inside "Mercado" but doesn't start a word.
      expect(d.search('erc'), isEmpty);
    });

    test('exact names first, then names that start with the query', () {
      final d = _directory();
      expect(d.search('jollibee').map((h) => h.name), ['Jollibee', 'Jollibee Azienda']);
      expect(d.search('j').length, 2);
      expect(d.search(' '), isEmpty);
    });

    test('the bundled places.json parses and has Cebu places', () {
      final d = PlaceRepository.parse(File('assets/data/places.json').readAsStringSync());
      expect(d.length, greaterThan(10000));
      final cit = d.search('Cebu Institute of Technology').first;
      expect(const Distance()(cit.point, const LatLng(10.2946, 123.8811)), lessThan(1000));
    });
  });

  test('search screen lists directory places after landmarks, near a landmark', () async {
    const landmark = Place(
      kind: PlaceKind.landmark,
      name: 'Ayala Center Cebu',
      point: LatLng(10.3180, 123.9050),
      codes: ['04L'],
    );
    final vm = PlaceSearchViewModel(
      landmarks: [landmark],
      service: PlaceSearchService(),
      directory: Future.value(_directory()),
    );
    vm.setQuery('sugbo');
    await Future<void>.delayed(Duration.zero);
    expect(vm.local, isEmpty);
    expect(vm.places.single.name, 'Sugbo Mercado');
    expect(vm.places.single.subtitle, 'Restaurant · near Ayala Center Cebu');

    // A place far from every landmark gets just its category.
    vm.setQuery('larsian');
    expect(vm.places.single.subtitle, 'Restaurant');
    vm.dispose();
  });
}
