import 'dart:io';

import 'hnp_config_sync.dart' as sync_cmd;
import 'hnp_evc_builder.dart' as evc_cmd;
import 'hnp_ios_prepare.dart' as prep_cmd;

Future<void> main() async {
  final actions = <String, ({String title, Future<void> Function() exec})>{
    '1': (
      title: '同步配置并编译全量 EVC (stub + remote)',
      exec: () => prep_cmd.main(<String>[]),
    ),
    '2': (
      title: '仅同步 tool/hnp_settings.json 到工程',
      exec: () => sync_cmd.main(<String>[]),
    ),
    '3': (
      title: '仅编译远端模块 hnp_remote.evc',
      exec: () => evc_cmd.main(<String>['--remote-only']),
    ),
    '4': (
      title: '直接按当前源码编译两个 EVC',
      exec: () => evc_cmd.main(<String>[]),
    ),
  };

  while (true) {
    stdout.writeln('\n=== Huff N Puff iOS 打包工具 ===');
    for (final entry in actions.entries) {
      stdout.writeln('  ${entry.key}. ${entry.value.title}');
    }
    stdout.writeln('  0. 退出');
    stdout.write('请选择 > ');
    await stdout.flush();
    final pick = stdin.readLineSync()?.trim();
    if (pick == null || pick == '0' || pick.toLowerCase() == 'q') return;
    final selected = actions[pick];
    if (selected == null) {
      stderr.writeln('无效选项，请重试。');
      continue;
    }
    exitCode = 0;
    await selected.exec();
    stdout.writeln(exitCode == 0 ? '已完成。' : '失败（exitCode=$exitCode）。');
  }
}
