import 'package:material_ui/material_ui.dart';

import '../core/model/models.dart';
import '../core/theme/octop_theme.dart';
import '../core/theme/octop_tokens.dart';
import 'glass.dart';

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: TextStyle(
                    fontSize: 13,
                    height: 19 / 13,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const Spacer(),
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(fontSize: 13, color: c.textTertiary),
            ),
        ],
      ),
    );
  }
}

class OctopCard extends StatelessWidget {
  const OctopCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final card = Glass(
      borderRadius: BorderRadius.circular(20),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return card;
    return Pressable(scaleDown: 0.985, onTap: onTap, child: card);
  }
}

class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.color, this.size = 7});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag({super.key, required this.text, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.octop.brand;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: tint,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class ThinProgress extends StatelessWidget {
  const ThinProgress({
    super.key,
    required this.progress,
    this.color,
    this.height = 4,
  });

  final double progress;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final value = progress.clamp(0.0, 1.0);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: c.bgTertiary,
        borderRadius: BorderRadius.circular(height),
      ),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: value,
        child: Container(
          decoration: BoxDecoration(
            color: color ?? c.brand,
            borderRadius: BorderRadius.circular(height),
          ),
        ),
      ),
    );
  }
}

class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.text,
    this.filled = true,
    this.onTap,
  });

  final String text;
  final bool filled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      scaleDown: 0.95,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        decoration: BoxDecoration(
          color: filled ? c.brandLight : Colors.transparent,
          borderRadius: BorderRadius.circular(radiusFull),
          border: filled ? null : Border.all(color: c.borderInput),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: c.textPrimary,
          ),
        ),
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Text(
          text,
          style: TextStyle(fontSize: 15, color: c.textTertiary),
        ),
      ),
    );
  }
}

class ApprovalCard extends StatelessWidget {
  const ApprovalCard({
    super.key,
    required this.approval,
    required this.onApprove,
    required this.onDeny,
  });

  final Approval approval;
  final VoidCallback onApprove;
  final VoidCallback onDeny;

  Color _riskColor(OctopColors c) => switch (approval.risk) {
        RiskLevel.low => c.success,
        RiskLevel.medium => c.warningText,
        RiskLevel.high => c.danger,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final risk = _riskColor(c);
    final canApprove = approval.allowed.contains('approve');
    final canReject = approval.allowed.contains('reject');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: risk.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: risk.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusDot(color: risk),
              const SizedBox(width: 8),
              Text(
                '需要你确认 · 风险${approval.risk.label}',
                style: TextStyle(fontSize: 11, color: risk),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            approval.action,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            approval.reason,
            style: TextStyle(fontSize: 15, color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          if (canApprove || canReject)
            Row(
              children: [
                if (canApprove)
                  PillButton(text: '允许', filled: true, onTap: onApprove),
                if (canApprove && canReject) const SizedBox(width: 10),
                if (canReject)
                  PillButton(text: '拒绝', filled: false, onTap: onDeny),
              ],
            )
          else
            Text(
              '这一步需要回复文字（${approval.allowed.join(' / ')}），请在网页端处理',
              style: TextStyle(fontSize: 13, color: c.textTertiary),
            ),
        ],
      ),
    );
  }
}
