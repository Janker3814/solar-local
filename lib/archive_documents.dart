import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

const _documents = MethodChannel('rct_monitor/documents');
const _jsonFiles = XTypeGroup(label: 'JSON', extensions: ['json']);
const _csvFiles = XTypeGroup(label: 'CSV', extensions: ['csv']);

Future<bool> saveArchiveDocument(
  String name,
  String mime,
  String contents,
) async {
  if (Platform.isWindows || Platform.isLinux) {
    final location = await getSaveLocation(
      suggestedName: name,
      acceptedTypeGroups: [mime == 'text/csv' ? _csvFiles : _jsonFiles],
    );
    if (location == null) return false;
    await File(location.path).writeAsString(contents);
    return true;
  }
  return await _documents.invokeMethod<String>('save', {
        'name': name,
        'mime': mime,
        'contents': contents,
      }) ==
      'saved';
}

Future<String?> openArchiveBackup() async {
  if (Platform.isWindows || Platform.isLinux) {
    final document = await openFile(acceptedTypeGroups: [_jsonFiles]);
    return document?.readAsString();
  }
  return _documents.invokeMethod<String>('open');
}
