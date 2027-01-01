const path = require('path');
const { getDefaultConfig } = require('expo/metro-config');

/**
 * Metro configuration for the YATL React Native Android client.
 *
 * Uses `expo/metro-config` so Expo CLI's `export:embed` serializer works
 * properly, watches the monorepo root so `../../src/*.res.mjs` imports
 * resolve, and supports compiled ReScript `.res.mjs` modules.
 */
const projectRoot = __dirname;
const workspaceRoot = path.resolve(projectRoot, '..');

const config = getDefaultConfig(projectRoot);

config.watchFolders = [workspaceRoot];

config.resolver.sourceExts = [
  ...new Set([...config.resolver.sourceExts, 'mjs', 'res.mjs']),
];

config.resolver.nodeModulesPaths = [
  path.resolve(projectRoot, 'node_modules'),
  path.resolve(workspaceRoot, 'node_modules'),
];

config.transformer.getTransformOptions = async () => ({
  transform: {
    experimentalImportSupport: false,
    inlineRequires: true,
  },
});

module.exports = config;
