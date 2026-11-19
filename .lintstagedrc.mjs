// lint-staged: que se ejecuta sobre los archivos PREPARADOS (git add) antes de cada commit.
//
// Los .java del microservicio pasan por Spotless (Palantir Java Format), el equivalente
// en Java del `dotnet format` del taller. Spotless corrige el formato y lint-staged vuelve
// a agregar los archivos corregidos al commit. Si Spotless falla (por ejemplo, un error
// de sintaxis que no puede formatear), el commit se cancela.
export default {
    'ms-production-packaging/**/*.java': (files) => `node tools/spotless.mjs apply ${files.map((f) => `"${f}"`).join(' ')}`,
};
