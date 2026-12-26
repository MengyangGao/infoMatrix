import 'package:flutter/material.dart';

enum LibraryBackupAction { save, restore }

class LibraryBackupDialog extends StatelessWidget {
  const LibraryBackupDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('资料库备份与恢复'),
      content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.backup_outlined,
                  size: 36, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text('迁移到新设备，或留一份本地副本', style: theme.textTheme.titleLarge),
              const SizedBox(height: 10),
              const Text('将订阅、分组、文章正文、随想和阅读状态保存为一个可携带的文件。还包含资料库设置和同步记录。'),
              const SizedBox(height: 20),
              Card.outlined(
                  child: ListTile(
                leading: const Icon(Icons.save_alt),
                title: const Text('导出备份'),
                subtitle: const Text('备份不加密，请保存在可信位置。'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, LibraryBackupAction.save),
              )),
              const SizedBox(height: 8),
              Card.outlined(
                  child: ListTile(
                leading: const Icon(Icons.settings_backup_restore),
                title: const Text('从备份恢复'),
                subtitle: const Text('先检查文件并预览数量。确认后仅能恢复到全新的空资料库。'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.pop(context, LibraryBackupAction.restore),
              )),
              const SizedBox(height: 16),
              Text('上限为 64 MiB 和 20 万行数据库记录。备份不包含设备缓存、待发通知和网络日志。',
                  style: theme.textTheme.bodySmall),
            ],
          ))),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('关闭'))
      ],
    );
  }
}
