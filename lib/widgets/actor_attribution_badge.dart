// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #9.
import 'package:material_ui/material_ui.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Compact semantic pill displaying an organization member's RBAC role.
class RoleBadge extends StatelessWidget {
  const RoleBadge({
    super.key,
    required this.role,
    this.compact = false,
  });

  final MemberRole role;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (Color fill, Color text) = switch (role) {
      MemberRole.admin => (
        palette.accentSoftFill,
        palette.accentOrangeText,
      ),
      MemberRole.technician => (
        palette.workingFill,
        palette.workingText,
      ),
      MemberRole.viewer => (
        palette.subtleSurface,
        palette.secondaryText,
      ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: text.withValues(alpha: 0.28),
          width: AppDimensions.borderWidth,
        ),
      ),
      child: Text(
        role.value.toUpperCase(),
        style: AppTypography.mono(
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.w700,
          color: text,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Verified non-PII attribution row showing `Full Name · STAFF-ID` and RoleBadge.
class ActorAttributionBadge extends StatelessWidget {
  const ActorAttributionBadge({
    super.key,
    required this.actor,
    this.compact = false,
  });

  final ActorSnapshot actor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return MergeSemantics(
      child: Semantics(
        label: 'Verified ${actor.displayLabel}, role ${actor.role.value}',
        child: ExcludeSemantics(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: compact ? 13 : 14,
                color: palette.primaryBrandText,
              ),
              Text(
                actor.displayLabel,
                style: AppTypography.mono(
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w700,
                  color: palette.primaryBrandText,
                ),
              ),
              RoleBadge(role: actor.role, compact: true),
            ],
          ),
        ),
      ),
    );
  }
}
