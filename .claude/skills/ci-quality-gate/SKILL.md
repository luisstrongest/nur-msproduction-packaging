---
name: ci-quality-gate
description: "Usar antes de cada commit o push en este repositorio, o cuando se pida revisar/ajustar el pipeline de CI, Husky, lint-staged, Spotless o SonarCloud. Explica el ciclo de continuous integration y como dejarlo en verde sin saltarse ningun gate."
---

# Ciclo de Continuous Integration (BC4)

## Los gates, en orden

| Momento | Herramienta | Que corre | Archivo |
| :------ | :---------- | :-------- | :------ |
| `git commit` | Husky `pre-commit` → lint-staged | Spotless (Palantir Java Format) sobre los `.java` preparados; corrige y re-agrega | `.husky/pre-commit`, `.lintstagedrc.mjs`, `tools/spotless.mjs` |
| `git commit` | Husky `pre-commit` | `./mvnw test` (unitarias) si el commit toca `ms-production-packaging/src` o el `pom.xml` | `.husky/pre-commit` |
| `git commit` | Husky `commit-msg` → commitlint | Conventional Commits con alcance obligatorio: `tipo(alcance): resumen` | `.husky/commit-msg`, `commitlint.config.js` |
| `git push` | Husky `pre-push` | `./mvnw verify`: tests unitarios + umbral JaCoCo (85 % lineas / 80 % ramas) | `.husky/pre-push` |
| PR a `develop`/`main` (y al pedir review) | GitHub Actions `Build` | `spotless:check` → `verify` → flujos de integracion → SonarCloud (quality gate) | `.github/workflows/build.yml` |
| push a `main` (merge) | GitHub Actions `Release` | job `build` (`verify` + integracion + SonarCloud) → job `release` (Docker Hub → SSH → `deploy.sh` → `monitor.sh`) | `.github/workflows/release.yml` |

## Reglas

0. `main` y `develop` estan protegidas: se trabaja en `feature/*` y se integra por PR.

1. **Nunca saltarse los hooks**: nada de `--no-verify` ni `HUSKY=0`. Si un hook falla, se corrige
   la causa.
2. **El formato lo decide Spotless**, no el editor. Si `spotless:check` falla en CI:
   `npm run format` (o `.\mvnw.cmd spotless:apply` dentro de `ms-production-packaging`) y commit
   `style(<alcance>): aplicar formato`.
3. Los mensajes de commit van en español, con tipo y alcance: `feat(paquete): ...`,
   `fix(orden): ...`, `test(integracion): ...`, `ci(sonar): ...`, `docs(ci): ...`.
   Sin menciones a IA ni trailers `Co-Authored-By`.
4. **No se bajan umbrales** (JaCoCo, PIT, quality gate de SonarCloud) para que el pipeline pase.
5. El token de SonarCloud solo vive en el secreto `SONAR_TOKEN` de GitHub; nunca en el `pom.xml`
   ni en archivos versionados.

## Verificacion local antes de push

```bash
npm run lint                                   # spotless:check de todo el proyecto
cd ms-production-packaging && ./mvnw -B verify # unitarias + cobertura
./mvnw -B -Pintegration test-compile failsafe:integration-test failsafe:verify
```

El pipeline esta en verde solo si los tres terminan con exit 0.
