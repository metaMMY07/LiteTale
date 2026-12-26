// Opt-in real network audit. No accounts, cookies or writes to remote shelves.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/sources/rules/rule_source.dart';

const live = bool.fromEnvironment('LITETALE_LIVE_SOURCES');
const receiptDirectory = String.fromEnvironment('LITETALE_LIVE_OUTPUT');
const sourceFile = String.fromEnvironment('LITETALE_SOURCE_FILE');

void _save(String name, Object report) {
  if (receiptDirectory.isEmpty) return;
  final dir = Directory(receiptDirectory)..createSync(recursive: true);
  File(
    '${dir.path}/$name.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
}

void main() {
  test(
    'live COPY discovers, searches, reads a complete chapter and decodes pages beyond five',
    () async {
      final transport = ComicHttpTransport();
      final api = ComicApi(
        config: ComicSourceConfig.copy,
        transport: transport,
      );
      final home = await api.loadHome();
      expect(home.recommendations, isNotEmpty);
      final search = await api.search('社長');
      expect(search.items, isNotEmpty);
      final reports = <Map<String, Object?>>[];
      for (final id in [
        'bachushengjiandeyongzhebianchenglenvhaizi',
        'sbrsteelballrun',
        'gebidejinglingtaiguolansan',
        'shezhangyujiuyuxing',
      ]) {
        final detail = await api.loadDetail(id);
        final catalog = await api.loadChapters(id);
        expect(catalog.items, isNotEmpty);
        final chapter =
            catalog.items[id == 'shezhangyujiuyuxing' &&
                    catalog.items.length > 8
                ? 8
                : 0];
        final content = await api.loadChapter(id, chapter.id, refresh: true);
        expect(content.isComplete, true);
        expect(content.pages.length, greaterThan(5));
        final images = ComicImageRepository(
          config: ComicSourceConfig.copy,
          transport: transport,
        );
        final decoded = <int>[];
        for (final index in {0, 5, content.pages.length - 1}) {
          final image = await images.load(content.pages[index]);
          final codec = await ui.instantiateImageCodec(image.bytes);
          final frame = await codec.getNextFrame();
          expect(frame.image.width, greaterThan(0));
          frame.image.dispose();
          codec.dispose();
          decoded.add(index);
        }
        images.clear();
        reports.add({
          'book': id,
          'title': detail.comic.title,
          'chapter': chapter.id,
          'declaredPages': content.chapter.size,
          'actualPages': content.pages.length,
          'decodedPages': decoded,
        });
        _save('copy-live', {'status': 'passed', 'books': reports});
        stdout.writeln(
          'LIVE COPY $id: ${content.pages.length} complete pages, decoded $decoded',
        );
      }
    },
    skip: !live,
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test(
    'audit every supplied novel rule through the production import and read engine',
    () async {
      final validations = parseRuleSourceImport(
        File(sourceFile).readAsStringSync(),
      );
      final reports = <Map<String, Object?>>[];
      for (final validation in validations) {
        final definition = validation.definition;
        if (definition == null) {
          reports.add({
            'index': validation.index,
            'status': 'import-rejected',
            'error': validation.error,
          });
          continue;
        }
        final row = <String, Object?>{
          'id': definition.id,
          'name': definition.name,
          'baseUrl': definition.baseUrl.toString(),
          'imported': true,
        };
        final engine = RuleSourceEngine(
          definition,
          limits: const RuleSourceLimits(
            requestTimeout: Duration(seconds: 8),
            operationTimeout: Duration(seconds: 16),
            maxPages: 3,
          ),
        );
        try {
          final found = await engine.search('魔法');
          row['searchItems'] = found.items.length;
          if (found.items.isEmpty) {
            throw StateError('Search returned no parsed books');
          }
          final book = found.items.first;
          final detail = await engine.detail(book.detailUrl);
          row['detailTitle'] = detail.title;
          final catalog = await engine.catalog(
            detail.catalogUrl.isEmpty ? detail.detailUrl : detail.catalogUrl,
            detailUrl: detail.detailUrl,
          );
          row['chapters'] = catalog.chapters.length;
          if (catalog.chapters.isEmpty) {
            throw StateError('Catalog returned no parsed chapters');
          }
          final content = await engine.chapter(
            catalog.chapters.first.url,
            detailUrl: detail.detailUrl,
          );
          row['contentLength'] = content.contentHtml.length;
          if (content.contentHtml.trim().isEmpty) {
            throw StateError('Empty chapter');
          }
          row['status'] = 'read-through';
        } on RuleSourceAccessException catch (error) {
          row.addAll({
            'status': 'site-access-required',
            'kind': error.issue.kind.name,
            'http': error.issue.statusCode,
            'message': error.issue.message,
          });
        } catch (error) {
          row.addAll({'status': 'failed', 'error': error.toString()});
        }
        reports.add(row);
        _save('provided-novel-sources-live', {
          'sources': reports,
          'total': validations.length,
          'complete': reports.length == validations.length,
        });
        stdout.writeln(
          'LIVE RULE ${row['name']}: ${row['status']} ${row['error'] ?? row['message'] ?? ''}',
        );
      }
      expect(reports.length, validations.length);
    },
    skip: !live || sourceFile.isEmpty,
    timeout: const Timeout(Duration(minutes: 12)),
  );
}
