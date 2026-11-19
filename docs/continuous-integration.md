# Continuous Integration — ms-production-packaging (BC4)

Aplicacion del taller de CI (ejemplo del docente en .NET: `jmacboy/modulo-cicd-2026`) al
microservicio Java/Spring Boot del Proyecto Final.

## Equivalencias con el taller

| Taller (.NET) | Este repositorio (Java / Maven) |
| :------------ | :------------------------------ |
| `package.json` raiz con Husky, lint-staged y commitlint | igual: `package.json` raiz |
| `.husky/pre-commit` → `npx lint-staged` | igual |
| `.lintstagedrc.mjs` → `dotnet format --include <archivos>` | `.lintstagedrc.mjs` → `node tools/spotless.mjs apply <archivos>` (Spotless + Palantir Java Format) |
| `.husky/commit-msg` → commitlint (conventional, alcance obligatorio) | igual |
| `.husky/pre-push` → `dotnet test` | `./mvnw verify` (unitarias + JaCoCo) |
| `dotnet restore` / `dotnet build` | `./mvnw compile` (dentro de `verify`) |
| `dotnet test --collect:"XPlat Code Coverage"` | `./mvnw verify` (surefire + JaCoCo) |
| `Inventory.IntTests` sin coverage | perfil `integration` (failsafe, sin agente JaCoCo) |
| `dotnet sonarscanner begin/end` | `sonar-maven-plugin:sonar` con `-Dsonar.qualitygate.wait=true` |

## Puesta en marcha local (una vez por clon)

```bash
npm install          # instala Husky, lint-staged y commitlint; "prepare" activa los hooks
```

A partir de ahi:

- `git commit` formatea los `.java` preparados y valida el mensaje.
- `git push` corre la suite unitaria con el umbral de cobertura.
- `npm run lint` / `npm run format` revisan o formatean todo el proyecto.

## Pipeline en GitHub Actions

`.github/workflows/ci.yml`, en cada push y PR a `main`:

1. `./mvnw -B spotless:check`
2. `./mvnw -B verify`
3. `./mvnw -B -Pintegration test-compile failsafe:integration-test failsafe:verify`
4. `./mvnw -B org.sonarsource.scanner.maven:sonar-maven-plugin:sonar -Dsonar.qualitygate.wait=true`

Los workflows previos (`unit-tests`, `integration-tests` con Postman, `contract-tests` con Pact)
se mantienen como evidencia del modulo de testing.

## SonarCloud

1. En sonarcloud.io, entrar con GitHub e importar `nur-msproduction-packaging`.
2. En *Administration → Analysis Method*, desactivar **Automatic Analysis**.
3. Generar un token y guardarlo en GitHub: *Settings → Secrets and variables → Actions →
   New repository secret*, nombre `SONAR_TOKEN`.
4. `sonar.organization` y `sonar.projectKey` estan en `ms-production-packaging/pom.xml`; si
   SonarCloud asigno otras claves, se cambian ahi.

## Uso de IA

El trabajo se hizo con Claude Code. Las reglas y skills usadas estan versionadas:
`CLAUDE.md` y `.claude/skills/ci-quality-gate/SKILL.md`.
