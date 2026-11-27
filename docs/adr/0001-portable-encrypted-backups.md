# 使用可跨系统恢复的加密备份

莫忘可在 Android 手机和 iPhone 上免登录离线使用，应用数据保存在本机。换机时，用户手动导出受独立备份口令保护的统一加密文件，携带日期条目、物品记录与照片以及账号凭据，在另一台支持的手机上导入。恢复依赖用户保留备份文件和相应口令。

导入时先验证口令和备份完整性。若本机已有数据，用户可先导出当前数据，再确认整体替换。校验或恢复失败时保留现有数据。

## 第 1 版文件格式

扩展名为 `.remember`。文件依次写入 8 字节 ASCII 标识 `REMEMBER`、1 字节版本号 `1`、16 字节随机盐，以及 libsodium 的 XChaCha20-Poly1305 Secretstream。使用完整文件的版本号选择解码规则，遇到未知版本应提示用户升级应用。

备份口令按 UTF-8 编码。使用 Argon2id 1.3、2 次操作、64 MiB 内存和文件的随机盐派生 32 字节密钥。上述参数固定在第 1 版，调整参数需有明确的兼容规则。Secretstream 头长 24 字节，明文以 64 KiB 分块加密，每块增加 17 字节认证数据。末块可以短于 64 KiB，并携带流结束标记。导入须验证每块和结束标记，拒绝篡改、截断和结束标记后的数据。

解密后的数据依次为 4 字节大端无符号 JSON 长度、UTF-8 JSON、照片原始字节。JSON 包含以下字段。

- `dates` 保存 `id`、`title`、`type`、`target_date`，以及可空的 `lunar_year`、`lunar_month`、`lunar_day`。负数农历月表示闰月。
- `items` 保存 `id`、`name`、`purchased_on`、`expires_on`、`produced_on`、`shelf_life_amount` 和 `shelf_life_unit`。日期字段为按 UTC 零点表示的纪元毫秒数。
- `photos` 按 `item_id`、`photo_index` 升序列出照片及其 `length`。JSON 后的照片原始字节按同一顺序连续写入，每张恰好占 `length` 字节。
- `credentials` 保存 `service`、`account`、`password`。换机后用目标设备的密钥重新保护这些记录。
- `reminders` 保存 `scope`、`entry_id`、`lead_days`、`hour`、`minute`。 `settings` 保存已设置的 `time_zone`。

导出使用 SQLite 中一致的记录快照。恢复后由目标设备建立本机密钥，并依据提醒设置安排未来通知。应用逐块读取照片并直接写入加密流，因此导出期间只暂存加密文件，内存用量也无需随照片总大小增长。分块格式增加了读取规则，多图备份和恢复可以共用有界读写流程。 [libsodium 流式加密](https://doc.libsodium.org/secret-key_cryptography/secretstream) · [libsodium 口令派生](https://doc.libsodium.org/password_hashing/default_phf)
