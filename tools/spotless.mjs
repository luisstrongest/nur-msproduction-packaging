// Ejecuta Spotless (linting/formateo Java) del microservicio desde la raiz del repo.
//
//   node tools/spotless.mjs check            -> todo el proyecto, falla si algo no cumple
//   node tools/spotless.mjs apply            -> formatea todo el proyecto
//   node tools/spotless.mjs apply a.java ... -> formatea solo esos archivos (lint-staged)
//
// Existe para que el hook funcione igual en Windows (mvnw.cmd) y en Linux/macOS (mvnw),
// y para traducir las rutas de lint-staged al parametro -DspotlessFiles de Spotless, que
// espera expresiones regulares y no rutas.
import { spawnSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const moduleDir = path.join(root, 'ms-production-packaging');
const [goal = 'check', ...files] = process.argv.slice(2);

if (!['check', 'apply'].includes(goal)) {
    console.error(`Uso: node tools/spotless.mjs <check|apply> [archivos...]`);
    process.exit(2);
}

const escapeRegex = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
// Ruta relativa al modulo, con cualquier separador (/ o \), como regex que Spotless
// compara contra la ruta absoluta de cada archivo.
const toPattern = (file) =>
    '.*' +
    path
        .relative(moduleDir, path.resolve(root, file))
        .split(/[\\/]/)
        .map(escapeRegex)
        .join('[\\\\/]');

const isWindows = process.platform === 'win32';
const runMaven = (extraArgs) =>
    spawnSync(isWindows ? '.\\mvnw.cmd' : './mvnw', ['-q', '-B', `spotless:${goal}`, ...extraArgs], {
        cwd: moduleDir,
        stdio: 'inherit',
        shell: isWindows,
    }).status ?? 1;

if (files.length === 0) {
    process.exit(runMaven([]));
}

// Por lotes: cmd.exe limita la linea de comandos a ~8000 caracteres y un commit grande
// (por ejemplo, un formateo masivo) la excede.
const BATCH_SIZE = 25;
for (let i = 0; i < files.length; i += BATCH_SIZE) {
    const batch = files.slice(i, i + BATCH_SIZE);
    const status = runMaven([`-DspotlessFiles=${batch.map(toPattern).join(',')}`]);
    if (status !== 0) {
        process.exit(status);
    }
}
