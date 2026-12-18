import 'package:rbj_core/rbj_core.dart';
import 'package:test/test.dart';

void main() {
  group('LevelCodec JSON round-trip & validation', () {
    test(
        'round-trips every tile kind, fixture, gate type, badge, and tool losslessly',
        () {
      final level = LevelCodec.fromJson({
        'id': 'codec_roundtrip',
        'name': 'Full Feature Room',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#E..W..R.X#',
          '#...I..G..#',
          '#P..#..G..#',
          '#...W..G..#',
          '#E..#..R..#',
          '###########',
        ],
        'player': {'x': 1, 'y': 2},
        'emitters': [
          {
            'id': 'e_red',
            'pos': {'x': 1, 'y': 1},
            'color': 'red',
            'fixedTargets': ['r_red']
          },
          {
            'id': 'e_blue',
            'pos': {'x': 1, 'y': 5},
            'color': 'blue'
          },
        ],
        'receivers': [
          {
            'id': 'r_red',
            'pos': {'x': 7, 'y': 1},
            'color': 'red',
            'badge': 'circle'
          },
          {
            'id': 'r_blue',
            'pos': {'x': 7, 'y': 5},
            'color': 'blue',
            'badge': 'diamond'
          },
        ],
        'pressurePlates': [
          {
            'id': 'p1',
            'pos': {'x': 1, 'y': 3},
            'badge': 'triangle'
          },
        ],
        'gates': [
          {
            'id': 'g_std',
            'pos': {'x': 7, 'y': 2},
            'kind': 'standard',
            'orientation': 'horizontal',
            'primarySource': 'p1',
          },
          {
            'id': 'g_inv',
            'pos': {'x': 7, 'y': 3},
            'kind': 'inverted',
            'orientation': 'vertical',
            'primarySource': 'r_red',
          },
          {
            'id': 'g_dual',
            'pos': {'x': 7, 'y': 4},
            'kind': 'dualColor',
            'orientation': 'vertical',
            'primarySource': 'r_red',
            'secondarySource': 'r_blue',
          },
        ],
        'items': [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 2, 'y': 1},
            'links': ['e_red', 'r_red']
          },
          {
            'id': 'v1',
            'kind': 'colorConverter',
            'pos': {'x': 2, 'y': 2}
          },
          {
            'id': 'j1',
            'kind': 'jammer',
            'pos': {'x': 2, 'y': 4},
            'jamTarget': 'g_std'
          },
          {
            'id': 'b1',
            'kind': 'crate',
            'pos': {'x': 2, 'y': 5}
          },
        ],
        'heldItem': {
          'id': 'c2',
          'kind': 'connector',
          'links': ['e_blue'],
        },
      });

      final encoded = LevelCodec.encodePretty(level);
      final decoded = LevelCodec.decode(encoded);

      expect(decoded.id, equals(level.id));
      expect(decoded.name, equals(level.name));
      expect(decoded.width, equals(11));
      expect(decoded.height, equals(7));
      expect(decoded.tiles, equals(level.tiles));
      expect(decoded.emitters, equals(level.emitters));
      expect(decoded.receivers, equals(level.receivers));
      expect(decoded.pressurePlates, equals(level.pressurePlates));
      expect(decoded.gates, equals(level.gates));
      expect(decoded.initialItems, equals(level.initialItems));
      expect(decoded.initialHeldItem, equals(level.initialHeldItem));
    });

    test('rejects invalid gate wiring or item placed on disallowed tile', () {
      expect(
        () => LevelCodec.fromJson({
          'id': 'bad_item_tile',
          'width': 5,
          'height': 3,
          'rows': ['#####', '#.IX#', '#####'],
          'player': {'x': 1, 'y': 1},
          'items': [
            {
              'id': 'b1',
              'kind': 'crate',
              'pos': {'x': 2, 'y': 1}
            },
          ],
        }),
        throwsArgumentError,
      );
    });
  });
}
