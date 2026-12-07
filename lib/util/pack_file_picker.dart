import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

enum PackFormat { bedrock, java, invalid, tooLarge }

const int maxPackFileBytes = 256 * 1024 * 1024;

const int maxPackUncompressedBytes = 1024 * 1024 * 1024;

const int maxPackEntries = 50000;

bool packArchiveTooLarge(Archive archive) {
  if (archive.length > maxPackEntries) return true;
  var total = 0;
  for (final f in archive) {
    if (!f.isFile) continue;
    total += f.size;
    if (total > maxPackUncompressedBytes) return true;
  }
  return false;
}

class PackInspection {
  final PackFormat format;
  final bool hasBehaviorContent;
  final String? name;
  const PackInspection({
    required this.format,
    this.hasBehaviorContent = false,
    this.name,
  });
}

bool isJunkPackEntry(String path) {
  if (path.startsWith('__MACOSX/') || path.contains('/__MACOSX/')) return true;
  final base = path.split('/').last;
  return base == '.DS_Store' || base == 'Thumbs.db' || base == 'desktop.ini';
}

String packRootPrefix(Archive archive) {
  String prefix = '';
  var bestDepth = 1 << 30;
  for (final f in archive.files) {
    if (!f.isFile || isJunkPackEntry(f.name)) continue;
    if (f.name.split('/').last != 'manifest.json') continue;
    final depth = '/'.allMatches(f.name).length;
    if (depth < bestDepth) {
      bestDepth = depth;
      prefix = f.name.substring(0, f.name.length - 'manifest.json'.length);
    }
  }
  return prefix;
}

PackInspection inspectPackBytes(List<int> bytes) {
  if (bytes.length > maxPackFileBytes) {
    return const PackInspection(format: PackFormat.tooLarge);
  }
  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    return const PackInspection(format: PackFormat.invalid);
  }
  if (packArchiveTooLarge(archive)) {
    return const PackInspection(format: PackFormat.tooLarge);
  }

  final prefix = packRootPrefix(archive);
  ArchiveFile? manifestFile;
  var hasMcmeta = false;
  var hasBehaviorFolders = false;
  for (final f in archive.files) {
    if (!f.isFile || isJunkPackEntry(f.name)) continue;
    if (f.name == '${prefix}manifest.json') manifestFile = f;
    if (f.name.split('/').last == 'pack.mcmeta') hasMcmeta = true;
    if (f.name.startsWith('${prefix}scripts/') ||
        f.name.startsWith('${prefix}functions/')) {
      hasBehaviorFolders = true;
    }
  }

  if (manifestFile == null) {
    return PackInspection(
      format: hasMcmeta ? PackFormat.java : PackFormat.invalid,
    );
  }

  String? name;
  var hasBehaviorModules = false;
  try {
    final json = jsonDecode(utf8.decode(manifestFile.content as List<int>));
    final n = json['header']?['name'] ?? json['name'];
    if (n is String && n.isNotEmpty) name = n;
    final modules = json['modules'];
    if (modules is List) {
      for (final m in modules) {
        final type = (m is Map ? m['type'] : null)?.toString().toLowerCase();
        if (type == 'data' || type == 'script' || type == 'javascript') {
          hasBehaviorModules = true;
        }
      }
    }
  } catch (_) {}

  return PackInspection(
    format: PackFormat.bedrock,
    hasBehaviorContent: hasBehaviorModules || hasBehaviorFolders,
    name: name,
  );
}

bool isPackFileName(String name) {
  final n = name.toLowerCase();
  return n.endsWith('.mcpack') || n.endsWith('.zip');
}

Future<({List<PlatformFile> files, bool rejected})> pickPackFiles({
  bool allowMultiple = false,
}) async {
  final bool useAny = !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  final type = useAny ? FileType.any : FileType.custom;
  final extensions = useAny ? null : ['mcpack', 'zip'];
  final picked = allowMultiple
      ? await FilePicker.pickFiles(type: type, allowedExtensions: extensions)
      : [?await FilePicker.pickFile(type: type, allowedExtensions: extensions)];

  final files = picked.where((f) => isPackFileName(f.name)).toList();
  return (files: files, rejected: files.length < picked.length);
}

Future<({Uint8List? bytes, bool tooLarge})> readStreamBounded(
  Stream<List<int>> stream, {
  int maxBytes = maxPackFileBytes,
}) async {
  final builder = BytesBuilder(copy: false);
  var total = 0;
  await for (final chunk in stream) {
    total += chunk.length;
    if (total > maxBytes) {
      return (bytes: null, tooLarge: true);
    }
    builder.add(chunk);
  }
  return (bytes: builder.takeBytes(), tooLarge: false);
}

Future<({Uint8List? bytes, bool tooLarge})> readPackBytesBounded(
  PlatformFile file, {
  int maxBytes = maxPackFileBytes,
}) async {
  final size = file.lengthSync() ?? await file.length();
  if (size != null && size > maxBytes) {
    return (bytes: null, tooLarge: true);
  }
  return readStreamBounded(file.readAsByteStream(), maxBytes: maxBytes);
}
