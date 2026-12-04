# Android 补充状态索引

50 张原型图分别对应到 Android 画面。页面错误、取消、空态、重试和系统处理结果按 [验收矩阵](coverage.tsv) 与 [测试报告](test-report.md) 追溯。

| 原型 | Android 画面 | 差异与核对 |
| --- | --- | --- |
| [P01 date-home](../../reference/prototype-captures/01-date-home.png) | [模拟器](screenshots/01-date-home.png) |  |
| [P02 date-search](../../reference/prototype-captures/02-date-search.png) | [模拟器](screenshots/P02-android-date-search-empty.png) |  |
| [P03 date-sort-sheet](../../reference/prototype-captures/03-date-sort-sheet.png) | [模拟器](screenshots/P03-android-date-sort.png) |  |
| [P04 date-past-expanded](../../reference/prototype-captures/04-date-past-expanded.png) | [模拟器](screenshots/P04-android-past-dates.png) |  |
| [P05 date-pin-reorder](../../reference/prototype-captures/05-date-pin-reorder.png) | [模拟器](screenshots/M13-pins-gap-open.png) | 置顶排序使用独立 SQLite，拖拽让位与持久化见 M13。 |
| [P06 date-detail-birthday](../../reference/prototype-captures/06-date-detail-birthday.png) | [模拟器](screenshots/P06-android-birthday-gregorian.png) |  |
| [P07 reminder-enabled](../../reference/prototype-captures/07-reminder-enabled.png) | [模拟器](screenshots/P07-android-reminder-enabled.png) |  |
| [P08 share-card](../../reference/prototype-captures/08-share-card.png) | [模拟器](screenshots/date-share.png) |  |
| [P09 share-card-dark-background](../../reference/prototype-captures/09-share-card-dark-background.png) | [模拟器](screenshots/T01-08-dark-share-charcoal.png) | 在共享编辑页实际选择炭黑背景。 |
| [P10 date-create-once](../../reference/prototype-captures/10-date-create-once.png) | [模拟器](screenshots/R01-07-current-02-date-create-once.png) |  |
| [P11 gregorian-calendar](../../reference/prototype-captures/11-gregorian-calendar.png) | [模拟器](screenshots/P11-android-gregorian-calendar.png) |  |
| [P12 gregorian-wheel](../../reference/prototype-captures/12-gregorian-wheel.png) | [模拟器](screenshots/P12-android-gregorian-wheel.png) |  |
| [P13 date-create-birthday](../../reference/prototype-captures/13-date-create-birthday.png) | [模拟器](screenshots/R01-07-current-05-date-create-birthday.png) |  |
| [P14 calendar-type-sheet](../../reference/prototype-captures/14-calendar-type-sheet.png) | [模拟器](screenshots/P14-android-calendar-type.png) |  |
| [P15 date-create-lunar](../../reference/prototype-captures/15-date-create-lunar.png) | [模拟器](screenshots/P15-android-date-lunar-form.png) |  |
| [P16 lunar-wheel](../../reference/prototype-captures/16-lunar-wheel.png) | [模拟器](screenshots/P16-android-lunar-wheel.png) |  |
| [P17 reminder-disabled](../../reference/prototype-captures/17-reminder-disabled.png) | [模拟器](screenshots/P17-android-reminder-disabled.png) |  |
| [P18 items-grid](../../reference/prototype-captures/18-items-grid.png) | [模拟器](screenshots/03-items-grid.png) |  |
| [P19 items-list](../../reference/prototype-captures/19-items-list.png) | [模拟器](screenshots/P19-android-items-list.png) |  |
| [P20 item-detail-purchase](../../reference/prototype-captures/20-item-detail-purchase.png) | [模拟器](screenshots/P20-android-item-purchased.png) |  |
| [P21 item-photo-second](../../reference/prototype-captures/21-item-photo-second.png) | [模拟器](screenshots/P21-android-item-second-photo.png) |  |
| [P22 item-photo-fullscreen](../../reference/prototype-captures/22-item-photo-fullscreen.png) | [模拟器](screenshots/P22-android-item-photo-fullscreen.png) |  |
| [P23 item-detail-expiry](../../reference/prototype-captures/23-item-detail-expiry.png) | [模拟器](screenshots/P23-android-item-expiry.png) |  |
| [P24 expiry-direct](../../reference/prototype-captures/24-expiry-direct.png) | [模拟器](screenshots/P24-android-item-expiry-direct.png) |  |
| [P25 expiry-calculated](../../reference/prototype-captures/25-expiry-calculated.png) | [模拟器](screenshots/P25-android-item-expiry-calculated.png) |  |
| [P26 item-create](../../reference/prototype-captures/26-item-create.png) | [模拟器](screenshots/R01-07-current-04-item-create.png) |  |
| [P27 photo-source-sheet](../../reference/prototype-captures/27-photo-source-sheet.png) | [模拟器](screenshots/P27-android-item-photo-source.png) |  |
| [P28 vault-auth-simulation](../../reference/prototype-captures/28-vault-auth-simulation.png) | [模拟器](screenshots/M17-vault-auth-waiting.png) | 产品使用 Android 原生身份验证。Flutter 画面为等待状态。[原生记录](logs/android-goal-vault-isolated-native.txt) |
| [P29 vault-locked](../../reference/prototype-captures/29-vault-locked.png) | [模拟器](screenshots/V01-01-android-vault-lock-panel.png) |  |
| [P30 vault-unlocked](../../reference/prototype-captures/30-vault-unlocked.png) | [模拟器](screenshots/R01-07-current-07-vault-unlocked.png) |  |
| [P31 credential-detail](../../reference/prototype-captures/31-credential-detail.png) | [模拟器](screenshots/V04-01-android-credential-detail-layout.png) |  |
| [P32 credential-edit](../../reference/prototype-captures/32-credential-edit.png) | [模拟器](screenshots/P32-android-dark-credential-edit.png) |  |
| [P33 credential-create](../../reference/prototype-captures/33-credential-create.png) | [模拟器](screenshots/P33-android-dark-credential-create.png) |  |
| [P34 settings](../../reference/prototype-captures/34-settings.png) | [模拟器](screenshots/10-settings.png) |  |
| [P35 appearance-sheet](../../reference/prototype-captures/35-appearance-sheet.png) | [模拟器](screenshots/11-appearance-sheet.png) |  |
| [P36 settings-dark](../../reference/prototype-captures/36-settings-dark.png) | [模拟器](screenshots/P36-android-system-dark-settings.png) |  |
| [P37 dates-dark](../../reference/prototype-captures/37-dates-dark.png) | [模拟器](screenshots/P37-android-system-dark-dates.png) |  |
| [P38 items-dark](../../reference/prototype-captures/38-items-dark.png) | [模拟器](screenshots/P38-android-system-dark-items.png) |  |
| [P39 timezone-sheet](../../reference/prototype-captures/39-timezone-sheet.png) | [模拟器](screenshots/P39-android-timezone-sheet.png) |  |
| [P40 warning-sheet](../../reference/prototype-captures/40-warning-sheet.png) | [模拟器](screenshots/P40-android-warning-sheet.png) |  |
| [P41 backup-home](../../reference/prototype-captures/41-backup-home.png) | [模拟器](screenshots/12-backup-home.png) |  |
| [P42 backup-export](../../reference/prototype-captures/42-backup-export.png) | [模拟器](screenshots/13-backup-export.png) |  |
| [P43 backup-restore](../../reference/prototype-captures/43-backup-restore.png) | [模拟器](screenshots/14-backup-restore.png) |  |
| [P44 backup-replace-confirm-simulation](../../reference/prototype-captures/44-backup-replace-confirm-simulation.png) | [模拟器](screenshots/P44-android-dark-replace-confirm.png) | 从真实加密备份校验进入整体替换，保留原生文件选择和测试用库。[备份记录](logs/android-goal-backup-ui-result.txt) |
| [P45 security](../../reference/prototype-captures/45-security.png) | [模拟器](screenshots/P45-android-device-security.png) |  |
| [P46 about](../../reference/prototype-captures/46-about.png) | [模拟器](screenshots/P46-android-about.png) |  |
| [P47 launch-preview](../../reference/prototype-captures/47-launch-preview.png) | [模拟器](screenshots/P47-android-launch-preview.png) |  |
| [P48 date-empty](../../reference/prototype-captures/48-date-empty.png) | [模拟器](screenshots/P48-android-empty-dates.png) |  |
| [P49 items-empty](../../reference/prototype-captures/49-items-empty.png) | [模拟器](screenshots/P49-android-empty-items.png) |  |
| [P50 vault-empty](../../reference/prototype-captures/50-vault-empty.png) | [模拟器](screenshots/P50-android-dark-empty-vault.png) |  |
