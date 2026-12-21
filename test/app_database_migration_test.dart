import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:robyne/core/database/app_database.dart';
import 'package:robyne/core/storage/local_file_store.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

/// Rewrites `PRAGMA user_version` the way a build that only knows an older
/// schemaVersion does: it opens the file, sees a version it does not know,
/// runs no migration for it and then stamps its own version back.
void _stampUserVersion(String databasePath, int version) {
  final handle = raw_sqlite.sqlite3.open(databasePath);
  try {
    handle.execute('PRAGMA user_version = $version');
  } finally {
    handle.close();
  }
}

int _readUserVersion(String databasePath) {
  final handle = raw_sqlite.sqlite3.open(
    databasePath,
    mode: raw_sqlite.OpenMode.readOnly,
  );
  try {
    return handle.select('PRAGMA user_version').first.values.first! as int;
  } finally {
    handle.close();
  }
}

void main() {
  test(
    're-opens a v4 file whose user_version an older build stamped back',
    () async {
      final tempDirectory = await Directory.systemTemp.createTemp(
        'robyne_database_version_test_',
      );
      addTearDown(() async {
        await tempDirectory.delete(recursive: true);
      });
      final fileStore = LocalFileStore(baseDirectory: tempDirectory);
      final databasePath = p.join(
        (await fileStore.dataDirectory()).path,
        'robyne.sqlite',
      );

      final first = AppDatabase.open(fileStore);
      await first
          .into(first.playlists)
          .insert(PlaylistsCompanion.insert(id: 'owned', name: 'Owned list'));
      await first.close();
      expect(_readUserVersion(databasePath), 4);

      // The older build ran here, stamped v3 back, and left the columns alone.
      _stampUserVersion(databasePath, 3);
      expect(_readUserVersion(databasePath), 3);

      final reopened = AppDatabase.open(fileStore);
      addTearDown(reopened.close);
      final playlists = await reopened.select(reopened.playlists).get();
      expect(playlists.map((row) => row.id), <String>['owned']);
      expect(playlists.single.name, 'Owned list');
      expect(playlists.single.description, '');
      expect(_readUserVersion(databasePath), 4);
    },
  );

  test(
    'accepts a file that is already migrated while claiming an older version',
    () async {
      final tempDirectory = await Directory.systemTemp.createTemp(
        'robyne_database_version_test_',
      );
      addTearDown(() async {
        await tempDirectory.delete(recursive: true);
      });
      final fileStore = LocalFileStore(baseDirectory: tempDirectory);
      final databasePath = p.join(
        (await fileStore.dataDirectory()).path,
        'robyne.sqlite',
      );

      final first = AppDatabase.open(fileStore);
      await first
          .into(first.playlists)
          .insert(
            PlaylistsCompanion.insert(
              id: 'owned',
              name: 'Owned list',
              description: const Value('kept'),
            ),
          );
      await first.close();

      // Even further back: v2 and v3 objects are already in the file.
      _stampUserVersion(databasePath, 1);

      final reopened = AppDatabase.open(fileStore);
      addTearDown(reopened.close);
      final playlist = await (reopened.select(
        reopened.playlists,
      )..where((row) => row.id.equals('owned'))).getSingle();
      expect(playlist.description, 'kept');
      expect(_readUserVersion(databasePath), 4);
    },
  );

  test('still adds v4 columns to a file that really predates them', () async {
    final tempDirectory = await Directory.systemTemp.createTemp(
      'robyne_database_version_test_',
    );
    addTearDown(() async {
      await tempDirectory.delete(recursive: true);
    });
    final fileStore = LocalFileStore(baseDirectory: tempDirectory);
    final databasePath = p.join(
      (await fileStore.dataDirectory()).path,
      'robyne.sqlite',
    );

    final handle = raw_sqlite.sqlite3.open(databasePath);
    handle.execute('''
      CREATE TABLE "playlists" (
        "id" TEXT NOT NULL,
        "name" TEXT NOT NULL,
        "is_favorites" INTEGER NOT NULL DEFAULT 0,
        "created_at" INTEGER NOT NULL,
        "updated_at" INTEGER NOT NULL,
        PRIMARY KEY ("id")
      )
    ''');
    handle.execute(
      'INSERT INTO "playlists" ("id", "name", "created_at", "updated_at") '
      "VALUES ('legacy', 'Legacy list', 0, 0)",
    );
    handle.execute('PRAGMA user_version = 3');
    handle.close();
    final migrated = AppDatabase.open(fileStore);
    addTearDown(migrated.close);
    final playlist = await migrated.select(migrated.playlists).getSingle();
    expect(playlist.id, 'legacy');
    expect(playlist.description, '');
    expect(playlist.coverUrl, isNull);
    expect(_readUserVersion(databasePath), 4);
  });
}
