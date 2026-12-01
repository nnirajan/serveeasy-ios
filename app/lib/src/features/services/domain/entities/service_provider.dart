import 'package:equatable/equatable.dart';

/// The business/person that performs a service, and where they are.
///
/// Named `ServiceProvider` (not `Provider`) to avoid confusion with the
/// `provider` package that flutter_bloc is built on.
final class ServiceProvider extends Equatable {
  const ServiceProvider({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String name;
  final String address;

  /// WGS84 degrees, same as `CLLocationCoordinate2D` on iOS — passed as-is
  /// to the native MapKit view for the pin.
  final double latitude;
  final double longitude;

  @override
  List<Object?> get props => [id, name, address, latitude, longitude];
}
