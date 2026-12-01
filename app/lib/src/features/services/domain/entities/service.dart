import 'package:equatable/equatable.dart';

import 'service_provider.dart';

/// A bookable service in the catalogue (e.g. "Deep house cleaning").
final class Service extends Equatable {
  const Service({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.priceCents,
    required this.duration,
    required this.isActive,
    required this.provider,
    this.imageUrl,
    this.distanceKm,
  });

  final String id;
  final String name;
  final String description;

  /// Server-defined category name (e.g. "Cleaning"). A `String`, not an enum,
  /// so new categories on the backend don't require an app release.
  final String category;

  /// Money as integer minor units (cents): 4550 = $45.50. Never `double` —
  /// floating point can't represent most decimal amounts exactly.
  final int priceCents;

  final Duration duration;

  /// Inactive services are shown as "Unavailable" and can't be booked.
  final bool isActive;

  final ServiceProvider provider;

  final String? imageUrl;

  /// Distance from the user, only present when the list was requested with
  /// the user's location (sort by distance). `null` = unknown.
  final double? distanceKm;

  bool get isBookable => isActive;

  @override
  List<Object?> get props => [
    id,
    name,
    description,
    category,
    priceCents,
    duration,
    isActive,
    provider,
    imageUrl,
    distanceKm,
  ];
}
