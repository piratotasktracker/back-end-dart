import 'package:mongo_dart/mongo_dart.dart';
import 'package:task_tracker_shared/task_tracker_shared.dart';

import 'postgres_support.dart';

/// Columns of a comment row joined with its author as `u`.
final commentColumns = 'c.id, c.task_id, c.text, c.created_at, ${userColumns('u', 'author_')}';

Comment commentFromRow(Map<String, dynamic> row) => Comment(
      id: '${row['id']}',
      taskId: '${row['task_id']}',
      text: row['text'] as String,
      createdAt: isoDate(row['created_at']),
      author: row['author_id'] == null ? null : userFromRow(row, 'author_'),
    );

Comment commentFromMongo(Map<String, dynamic> document, Map<String, User> users) => Comment(
      id: (document['_id'] as ObjectId).oid,
      taskId: document['taskId'] as String,
      text: document['text'] as String,
      createdAt: document['created_at'] as String,
      author: users[document['authorId']],
    );
