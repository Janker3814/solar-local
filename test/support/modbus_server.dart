import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

typedef ModbusPduReply = List<int>? Function(int unit, Uint8List pdu);

typedef ModbusReply = List<int>? Function(int address, int count);

/// Independent FC03 wire fixture, synthetic data only.
class ModbusServer {
  ModbusServer._(
    this.server,
    this.reply,
    this.fragment,
    this.corrupt,
    this.pduReply,
  ) {
    server.listen((socket) {
      sockets.add(socket);
      final buffer = <int>[];
      var pending = Future<void>.value();
      socket.listen((chunk) {
        buffer.addAll(chunk);
        while (buffer.length >= 7) {
          final length = (buffer[4] << 8) | buffer[5];
          if (length < 2 || length > 254) {
            throw StateError('Invalid Modbus length');
          }
          final size = 6 + length;
          if (buffer.length < size) break;
          final request = Uint8List.fromList(buffer.sublist(0, size));
          buffer.removeRange(0, size);
          pending = pending.then((_) async {
            requests.add(request);
            final data = ByteData.sublistView(request);
            if (data.getUint16(2) != 0) throw StateError('Expected Modbus TCP');
            List<int>? body;
            if (pduReply case final handler?) {
              body = handler(request[6], Uint8List.sublistView(request, 7));
            } else {
              if (request[7] != 3 || data.getUint16(4) != 6) {
                throw StateError('Expected read-only Modbus TCP request');
              }
              final payload = reply(data.getUint16(8), data.getUint16(10));
              if (payload == null) return;
              body = payload.isEmpty
                  ? [0x83, 2]
                  : [3, payload.length, ...payload];
            }
            if (body == null) return;
            final header = ByteData(7)
              ..setUint16(0, data.getUint16(0))
              ..setUint16(4, body.length + 1)
              ..setUint8(6, request[6]);
            var frame = [...Uint8List.sublistView(header), ...body];
            frame = corrupt?.call(frame) ?? frame;
            if (fragment && frame.length > 7) {
              socket.add(frame.sublist(0, 3));
              await socket.flush();
              await Future<void>.delayed(const Duration(milliseconds: 1));
              socket.add(frame.sublist(3, 7));
              await socket.flush();
              await Future<void>.delayed(const Duration(milliseconds: 1));
              socket.add(frame.sublist(7));
            } else {
              socket.add(frame);
            }
          });
        }
      }, onError: (Object _) {});
    });
  }
  final ServerSocket server;
  final ModbusReply reply;
  final bool fragment;
  final ModbusPduReply? pduReply;
  final List<int> Function(List<int>)? corrupt;
  final sockets = <Socket>[];
  final requests = <Uint8List>[];
  int get port => server.port;
  static Future<ModbusServer> start(
    ModbusReply reply, {
    bool fragment = false,
    List<int> Function(List<int>)? corrupt,
    ModbusPduReply? pduReply,
    InternetAddress? bindAddress,
  }) async => ModbusServer._(
    await ServerSocket.bind(bindAddress ?? InternetAddress.loopbackIPv4, 0),
    reply,
    fragment,
    corrupt,
    pduReply,
  );
  Future<void> close() async {
    for (final socket in sockets) {
      socket.destroy();
    }
    await server.close();
  }
}

List<int> u16(int value) => [(value >> 8) & 255, value & 255];
List<int> u32(int value) => [...u16(value >> 16), ...u16(value)];
List<int> textRegisters(String text, int registers) => [
  ...text.codeUnits,
  ...List.filled(registers * 2 - text.length, 0),
];
