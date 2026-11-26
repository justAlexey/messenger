import "dart:convert";

import "package:drift/drift.dart";

class MapToJsonConverter extends TypeConverter<Map<String, Object?>, String> {
  const MapToJsonConverter();
  @override
  Map<String, Object?> fromSql(String fromDb) => jsonDecode(fromDb);
  @override
  String toSql(Map<String, Object?> value) => jsonEncode(value);
}
