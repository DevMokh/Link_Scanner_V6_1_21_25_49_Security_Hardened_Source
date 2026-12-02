/// Compile-time feature gates for capabilities reserved for internal builds.
/// Public builds keep privileged developer-only integrations disabled.
const bool kEnableChromiumAdminSettings = bool.fromEnvironment(
  'ENABLE_CHROMIUM_ADMIN_SETTINGS',
  defaultValue: false,
);
