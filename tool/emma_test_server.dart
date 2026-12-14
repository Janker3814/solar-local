import 'dart:io';

import '../test/support/emma_gateway.dart';

Future<void> main(List<String> arguments) async {
  final address = InternetAddress(arguments.single);
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  if (!interfaces.any((interface) => interface.addresses.contains(address))) {
    throw ArgumentError(
      'The fixture must bind to an IPv4 address on this host',
    );
  }
  final server = await startTestEmmaGateway(bindAddress: address);
  stdout.writeln(server.port);
}
