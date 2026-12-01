/// In-memory data for the mock server, seeded on startup.
///
/// Records are stored in the exact JSON shape the API returns (snake_case),
/// so handlers can send them without a mapping layer. Restarting the server
/// resets everything — handy when re-recording the demo.
class MockDb {
  MockDb() {
    _seed();
  }

  /// Demo login shown in the README. Plain-text passwords are acceptable
  /// ONLY because this is a throwaway mock; a real backend stores hashes.
  static const demoEmail = 'demo@serveeasy.app';
  static const demoPassword = 'password123';

  final users = <Map<String, Object?>>[];
  final services = <Map<String, Object?>>[];
  final bookings = <Map<String, Object?>>[];

  /// Registered push tokens -> user id (`POST /devices`).
  final devices = <String, String>{};

  var _nextId = 100;

  /// Unique id with a readable prefix, e.g. `bkg_101`.
  String newId(String prefix) => '${prefix}_${_nextId++}';

  Map<String, Object?>? findServiceById(String id) =>
      services.where((s) => s['id'] == id).firstOrNull;

  Map<String, Object?>? findBookingById(String id) =>
      bookings.where((b) => b['id'] == id).firstOrNull;

  /// Slot ids encode service + start time: `svc_2|1764633600000`.
  static String slotId(String serviceId, DateTime startsAt) =>
      '$serviceId|${startsAt.millisecondsSinceEpoch}';

  /// Reverses [slotId]; null if the id is malformed.
  static ({String serviceId, DateTime startsAt})? parseSlotId(String id) {
    final parts = id.split('|');
    final millis = parts.length == 2 ? int.tryParse(parts[1]) : null;
    if (millis == null) return null;
    return (
      serviceId: parts[0],
      startsAt: DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true),
    );
  }

  /// A slot is taken if any non-cancelled booking starts at the same time.
  bool isSlotTaken(String serviceId, DateTime startsAt) => bookings.any(
    (b) =>
        b['service_id'] == serviceId &&
        b['status'] != 'CANCELLED' &&
        DateTime.parse(b['starts_at']! as String).isAtSameMomentAs(startsAt),
  );

  // ---------------------------------------------------------------------------
  // Seed
  // ---------------------------------------------------------------------------

  void _seed() {
    users.add({
      'id': 'usr_1',
      'name': 'Demo Customer',
      'email': demoEmail,
      'password': demoPassword,
    });

    // Real coordinates around Sydney so MapKit pins land in sensible places.
    // (Set the simulator location: Features > Location > Custom Location,
    // lat -33.8688, lng 151.2093.)
    const providers = [
      (
        id: 'prv_1',
        name: 'Sparkle Cleaning Co',
        address: '1 George St, Sydney',
        lat: -33.8615,
        lng: 151.2080,
      ),
      (
        id: 'prv_2',
        name: 'PipeFix Plumbing',
        address: '45 Oxford St, Darlinghurst',
        lat: -33.8790,
        lng: 151.2160,
      ),
      (
        id: 'prv_3',
        name: 'Bright Spark Electrical',
        address: '200 Crown St, Surry Hills',
        lat: -33.8840,
        lng: 151.2140,
      ),
      (
        id: 'prv_4',
        name: 'Glow Beauty Studio',
        address: '12 Military Rd, Neutral Bay',
        lat: -33.8310,
        lng: 151.2190,
      ),
      (
        id: 'prv_5',
        name: 'Green Thumb Gardens',
        address: '88 Glebe Point Rd, Glebe',
        lat: -33.8790,
        lng: 151.1850,
      ),
      (
        id: 'prv_6',
        name: 'Easy Move Removals',
        address: '5 Bondi Rd, Bondi',
        lat: -33.8915,
        lng: 151.2650,
      ),
    ];

    // (name, category, price, minutes, provider index, active)
    // Photos per category are in [_categoryImages].
    const catalogue = [
      ('Standard home clean', 'Cleaning', 89.0, 120, 0, true),
      ('Deep house clean', 'Cleaning', 189.5, 240, 0, true),
      ('End of lease clean', 'Cleaning', 349.0, 300, 0, true),
      ('Oven clean', 'Cleaning', 79.0, 60, 0, true),
      ('Window cleaning', 'Cleaning', 120.0, 90, 0, false),
      ('Blocked drain', 'Plumbing', 145.0, 60, 1, true),
      ('Leaking tap repair', 'Plumbing', 95.0, 45, 1, true),
      ('Hot water service', 'Plumbing', 220.0, 120, 1, true),
      ('Toilet repair', 'Plumbing', 110.0, 60, 1, true),
      ('Gas fitting', 'Plumbing', 180.0, 90, 1, true),
      ('Power point install', 'Electrical', 130.0, 60, 2, true),
      ('Ceiling fan install', 'Electrical', 165.0, 90, 2, true),
      ('Safety switch check', 'Electrical', 99.0, 45, 2, true),
      ('Lighting upgrade', 'Electrical', 240.0, 150, 2, false),
      ('Smoke alarm service', 'Electrical', 85.0, 30, 2, true),
      ('Haircut & style', 'Beauty', 65.0, 45, 3, true),
      ('Manicure', 'Beauty', 45.5, 40, 3, true),
      ('Facial treatment', 'Beauty', 110.0, 60, 3, true),
      ('Massage 60 min', 'Beauty', 95.0, 60, 3, true),
      ('Brow shaping', 'Beauty', 30.0, 20, 3, true),
      ('Lawn mowing', 'Gardening', 60.0, 60, 4, true),
      ('Hedge trimming', 'Gardening', 85.0, 90, 4, true),
      ('Garden clean-up', 'Gardening', 150.0, 180, 4, true),
      ('Tree pruning', 'Gardening', 210.0, 120, 4, false),
      ('Irrigation repair', 'Gardening', 125.0, 90, 4, true),
      ('Studio apartment move', 'Moving', 299.0, 180, 5, true),
      ('2-bedroom move', 'Moving', 549.0, 300, 5, true),
      ('Furniture assembly', 'Moving', 90.0, 60, 5, true),
      ('Packing service', 'Moving', 180.0, 180, 5, true),
      ('Single item delivery', 'Moving', 75.0, 45, 5, true),
    ];

    for (final (i, item) in catalogue.indexed) {
      final (name, category, price, minutes, providerIndex, active) = item;
      final p = providers[providerIndex];
      services.add({
        'id': 'svc_${i + 1}',
        'name': name,
        'description':
            '$name by ${p.name}. Fully insured professionals, all '
            'equipment supplied. Price includes GST.',
        'category': category,
        'price': price,
        'duration_minutes': minutes,
        'is_active': active,
        // One photo per category (needs internet; the app shows an icon if
        // it fails to load). Credits: mock_server/README.md.
        'image_url': _categoryImages[category],
        'provider': {
          'id': p.id,
          'name': p.name,
          'address': p.address,
          'lat': p.lat,
          'lng': p.lng,
        },
      });
    }

    // One booking per status so every "My bookings" tab has content.
    // Local-time hours (same grid as the slots endpoint: 09:00–16:00),
    // stored as UTC.
    final now = DateTime.now();
    DateTime at(int days, int hour) =>
        DateTime(now.year, now.month, now.day + days, hour).toUtc();

    _seedBooking('bkg_1', 'svc_2', at(2, 10), ['PENDING']);
    _seedBooking('bkg_2', 'svc_6', at(3, 14), ['PENDING', 'CONFIRMED']);
    _seedBooking('bkg_3', 'svc_16', at(-5, 11), [
      'PENDING',
      'CONFIRMED',
      'IN_PROGRESS',
      'COMPLETED',
    ]);
    _seedBooking('bkg_4', 'svc_21', at(-2, 15), ['PENDING', 'CANCELLED']);
  }

  /// Adds a booking whose timeline walks through [statuses], one hour apart,
  /// ending a day before [startsAt].
  void _seedBooking(
    String id,
    String serviceId,
    DateTime startsAt,
    List<String> statuses,
  ) {
    final service = findServiceById(serviceId)!;
    final minutes = service['duration_minutes']! as int;
    final provider = service['provider']! as Map<String, Object?>;
    final firstChange = startsAt.subtract(
      Duration(days: 1, hours: statuses.length),
    );

    final timeline = [
      for (final (i, status) in statuses.indexed)
        {
          'status': status,
          'at': firstChange.add(Duration(hours: i)).toIso8601String(),
        },
    ];

    bookings.add({
      'id': id,
      'user_id': 'usr_1',
      'service_id': serviceId,
      'service_name': service['name'],
      'provider_name': provider['name'],
      'price': service['price'],
      'starts_at': startsAt.toIso8601String(),
      'ends_at': startsAt.add(Duration(minutes: minutes)).toIso8601String(),
      'status': statuses.last,
      'updated_at': timeline.last['at'],
      'notes': null,
      'timeline': timeline,
    });
  }

  /// Freely licensed photos from Wikimedia Commons (960px thumbnails), one
  /// per category. Authors and licences are credited in the README.
  static const _wikimedia =
      'https://thumb.wikimedia.org/wikipedia/commons/thumb';
  static const _categoryImages = {
    'Cleaning':
        '$_wikimedia/6/6e/Panasonic_MCE8013_vacuum_cleaner_close.jpg/960px-Panasonic_MCE8013_vacuum_cleaner_close.jpg',
    'Plumbing':
        '$_wikimedia/1/1e/Straight_Pipe_Wrench_3C.jpg/960px-Straight_Pipe_Wrench_3C.jpg',
    'Electrical':
        '$_wikimedia/7/79/ELEC_Practical_Bays_Level_2_Wiring_Hands_On_Wolverhampton.jpg/960px-ELEC_Practical_Bays_Level_2_Wiring_Hands_On_Wolverhampton.jpg',
    'Beauty':
        '$_wikimedia/2/2f/Nail_technician_applies_a_nail_design_at_a_manicure_table_during_a_salon_appointment.jpg/960px-Nail_technician_applies_a_nail_design_at_a_manicure_table_during_a_salon_appointment.jpg',
    'Gardening':
        '$_wikimedia/3/3d/Man_mowing_lawn_in_a_lush_garden.jpg/960px-Man_mowing_lawn_in_a_lush_garden.jpg',
    'Moving':
        '$_wikimedia/8/81/Open_Cardboard_Moving_Box_%2832067347137%29.jpg/960px-Open_Cardboard_Moving_Box_%2832067347137%29.jpg',
  };
}
