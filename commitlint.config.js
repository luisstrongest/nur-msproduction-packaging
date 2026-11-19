// Mensajes de commit con Conventional Commits: <tipo>(<alcance>): <resumen>
// Ejemplos: feat(paquete): ..., fix(orden): ..., test(contrato): ..., ci(sonar): ...
//
// Se validan todos los mensajes salvo los que genera el propio git.
const allowedGitMessages = [
    // `git commit --fixup/--squash`, consumidos por `git rebase --autosquash`.
    /^(amend|fixup|squash)! /,
    // `git revert`: `Revert "<resumen>"` mas el SHA revertido.
    /^(Revert|Reapply) ".+"\r?\n\r?\nThis reverts commit [0-9a-f]{7,40}/,
    // Merges creados por git o por GitHub.
    /^Merge (branch|pull request|remote-tracking branch) /,
];

export default {
    extends: ['@commitlint/config-conventional'],
    defaultIgnores: false,
    rules: {
        'scope-empty': [2, 'never'],
    },
    ignores: allowedGitMessages.map((pattern) => (message) => pattern.test(message)),
};
