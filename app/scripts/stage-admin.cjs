const { cpSync, existsSync } = require('node:fs');
const { resolve } = require('node:path');

const web = resolve(__dirname, '../build/web');
if (!existsSync(resolve(web, 'main.dart.js'))) {
  throw new Error('Compile o app Flutter Web antes de publicar.');
}

cpSync(resolve(__dirname, '../../admin-web'), resolve(web, 'admin'), {
  recursive: true,
});
