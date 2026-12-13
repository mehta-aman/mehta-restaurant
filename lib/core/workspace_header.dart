import 'package:flutter/material.dart';
import 'app_typography.dart';

class WorkspaceTitle extends StatelessWidget {
  const WorkspaceTitle(this.title, {super.key, this.compact = false});
  final String title;
  final bool compact;

  @override
  Widget build(BuildContext context) => Text(
    title,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AppTypography.page(compact).copyWith(color: Theme.of(context).colorScheme.onSurface),
  );
}

class WorkspaceHeader extends StatelessWidget implements PreferredSizeWidget {
  const WorkspaceHeader(this.title, {super.key, this.subtitle, this.leading, this.actions = const []});
  final String title;
  static const actionStyle = TextStyle(fontFamily: AppTypography.body, fontSize: 13, fontWeight: FontWeight.w600);
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  @override
  Size get preferredSize => Size.fromHeight(subtitle == null ? 72 : 94);

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 680;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 24, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    ?leading,
                    Expanded(child: WorkspaceTitle(title, compact: compact)),
                    ...actions,
                  ],
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
            ],
          ),
        );
      },
    ),
  );
}
