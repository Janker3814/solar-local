import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// Read-only Modbus TCP transport. No write function codes are exposed.
class ModbusReadException implements Exception {
  const ModbusReadException(this.code);
  final int code;
}

class ModbusTcpReader {
  ModbusTcpReader(this.socket, this.unitId, this.timeout)
    : chunks = StreamIterator(socket);
  final Socket socket;
  final int unitId;
  final Duration timeout;
  final StreamIterator<Uint8List> chunks;
  final List<int> _buffer = [];
  int _transaction = 0;
  bool _closed = false;

  Future<ByteData> _take(int count) async {
    while (_buffer.length < count) {
      if (!await chunks.moveNext()) {
        throw const FormatException('Connection closed during Modbus response');
      }
      _buffer.addAll(chunks.current);
      if (_buffer.length > 4096) {
        throw const FormatException('Excess Modbus data');
      }
    }
    final result = ByteData.sublistView(
      Uint8List.fromList(_buffer.take(count).toList()),
    );
    _buffer.removeRange(0, count);
    return result;
  }

  Future<ByteData> read(int address, int count, {int? targetUnit}) async {
    if (address < 0 || count < 1 || count > 125 || address + count > 65536) {
      throw ArgumentError('Invalid register range');
    }
    final pdu = ByteData(5)
      ..setUint8(0, 3)
      ..setUint16(1, address)
      ..setUint16(3, count);
    final body = await _request(
      Uint8List.sublistView(pdu),
      targetUnit ?? unitId,
    );
    if (body.lengthInBytes != count * 2 + 2 || body.getUint8(1) != count * 2) {
      throw const FormatException('Invalid Modbus register response');
    }
    return ByteData.sublistView(body, 2);
  }

  /// Reads one Huawei device-list page on the gateway (FC 0x2B, MEI 0x0E).
  Future<ByteData> readDeviceListPage(int objectId) =>
      _request(Uint8List.fromList([0x2b, 0x0e, 3, objectId]), 0);

  Future<ByteData> _request(Uint8List pdu, int targetUnit) async {
    if (_closed) throw const FormatException('Modbus connection closed');
    if (targetUnit < 0 || targetUnit > 255) {
      throw ArgumentError('Invalid Modbus unit');
    }
    final transaction = _transaction = (_transaction + 1) & 0xffff;
    final request = ByteData(7 + pdu.length)
      ..setUint16(0, transaction)
      ..setUint16(4, pdu.length + 1)
      ..setUint8(6, targetUnit);
    Uint8List.sublistView(request).setRange(7, request.lengthInBytes, pdu);
    socket.add(Uint8List.sublistView(request));
    try {
      return await _response(
        transaction,
        targetUnit,
        pdu.first,
      ).timeout(timeout);
    } on TimeoutException {
      // Do not reuse a pending stream read or accept a stale optional reply.
      _closed = true;
      socket.destroy();
      rethrow;
    } on FormatException {
      _closed = true;
      socket.destroy();
      rethrow;
    } on SocketException {
      _closed = true;
      rethrow;
    }
  }

  Future<ByteData> _response(
    int transaction,
    int targetUnit,
    int function,
  ) async {
    final header = await _take(7);
    final length = header.getUint16(4);
    if (header.getUint16(0) != transaction ||
        header.getUint16(2) != 0 ||
        header.getUint8(6) != targetUnit ||
        length < 3 ||
        length > 254) {
      throw const FormatException('Invalid Modbus header');
    }
    final body = await _take(length - 1);
    if (body.getUint8(0) == (function | 0x80) && body.lengthInBytes == 2) {
      throw ModbusReadException(body.getUint8(1));
    }
    if (body.getUint8(0) != function) {
      throw const FormatException('Unexpected Modbus function');
    }
    return body;
  }

  Future<ByteData?> optional(int address, int count, {int? targetUnit}) async {
    if (_closed) return null;
    try {
      return await read(address, count, targetUnit: targetUnit);
    } on ModbusReadException catch (error) {
      // Only missing registers are optional. Permission/device errors are failures.
      if (error.code == 2) return null;
      rethrow;
    }
  }

  Future<void> close() async {
    socket.destroy();
    await chunks.cancel();
  }
}
