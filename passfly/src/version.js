'use strict';

const { version } = require('../package.json');

// GIT_SHA y BUILD_TIME los inyecta CI al construir la imagen (ver Dockerfile).
const commit = (process.env.GIT_SHA || 'dev').slice(0, 7);
const builtAt = process.env.BUILD_TIME || 'local';

module.exports = { version, commit, builtAt };
