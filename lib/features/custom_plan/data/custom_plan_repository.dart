import '../../../core/database/app_database.dart';
import '../../../core/utils/uuid.dart';
import '../domain/custom_plan.dart';

const String customPlanSettingKey = 'custom_plan_v1';

/// 把自定义计划作为一个版本化 JSON 文档存放在 app_settings。
///
/// 这样不需要改动 Drift 生成代码；文档内部仍然使用稳定 id、时间戳和
/// 软删除，以后接同步时可以把这些记录逐条搬到同步表中。
class CustomPlanRepository {
  final AppDatabase db;

  const CustomPlanRepository(this.db);

  Future<CustomPlanData> load() async {
    final row =
        await (db.select(db.appSettings)
              ..where((setting) => setting.key.equals(customPlanSettingKey)))
            .getSingleOrNull();
    if (row == null || row.value.trim().isEmpty) {
      return CustomPlanData.empty(
        deviceId: generateUuidV7(),
        now: DateTime.now().toUtc().toIso8601String(),
      );
    }
    try {
      return CustomPlanData.deserialize(row.value);
    } catch (_) {
      return CustomPlanData.empty(
        deviceId: generateUuidV7(),
        now: DateTime.now().toUtc().toIso8601String(),
      );
    }
  }

  Future<void> save(CustomPlanData data) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final next = data.copyWith(updatedAt: now);
    await db.customStatement(
      'INSERT INTO app_settings (key, value) VALUES (?, ?) '
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      [customPlanSettingKey, next.serialize()],
    );
  }

  String newId() => generateUuidV7();

  String nowIso() => DateTime.now().toUtc().toIso8601String();
}
