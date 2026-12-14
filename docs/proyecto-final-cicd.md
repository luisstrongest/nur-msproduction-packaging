# Proyecto Final — Ciclo CI/CD de BC4 (ms-production-packaging)

Entrega del Proyecto Final del módulo de CI/CD: cada requisito y dónde está la evidencia.

## Requisito → evidencia

| Requisito | Implementación | Evidencia |
| :-------- | :------------- | :-------- |
| **Pre-commit: formateo** | `.husky/pre-commit` → `lint-staged` → `tools/spotless.mjs` (Spotless + Palantir Java Format) | Un `.java` mal formateado queda formateado dentro del commit |
| **Pre-commit: unit tests** | `.husky/pre-commit` → `./mvnw test` si el commit toca `ms-production-packaging/src` o el `pom.xml` | Un test roto cancela el commit |
| **CI: compilación** | `build.yml`: `./mvnw verify` (compile → test → JaCoCo) | Run de *Build* en el PR |
| **CI: análisis en SonarCloud** | `build.yml`: `sonar-maven-plugin` con `sonar.qualitygate.wait=true` | Comentario/check de SonarCloud en el PR; proyecto `luisstrongest_nur-msproduction-packaging` |
| **CI: coverage en SonarCloud** | JaCoCo genera `jacoco.xml`, que el scanner sube (`sonar.coverage.jacoco.xmlReportPaths`) | Métrica *Coverage* en SonarCloud y badge del README |
| **Release: 2 jobs** | `release.yml`: `build` y `release` (`needs: build`) | Grafo de 2 jobs en el run de *Release* |
| **Job build: compilación y tests** | `./mvnw verify` + flujos de integración (failsafe) + SonarCloud de `main` | Paso verde del job `build` |
| **Job release: release en una VM en internet por SSH y Docker** | Imagen a Docker Hub `:<sha>` → `scp` de `deploy/` → SSH → `deploy.sh <sha>` (`docker compose pull` + `up -d`) en un VPS Ubuntu (Contabo) | `http://<servidor>:8082/actuator/info` muestra el sha del commit |
| **Monitoreo después del release** | `monitor.sh` en el pipeline + **Dozzle** (logs en vivo) en el servidor | *Summary* del run con el reporte; Dozzle por túnel SSH ([monitoreo.md](monitoreo.md)) |
| **main y develop bloqueadas** | *Branch protection* en GitHub (ver abajo) | Un `git push origin main` directo es rechazado |
| **Build solo en PR o al pedir review** | `on: pull_request` con `types: [opened, synchronize, reopened, review_requested]` | No hay runs de *Build* por push |
| **Release solo en push a main** | `on: push: branches: [main]` | El run de *Release* aparece solo al mergear a `main` |

## Flujo de trabajo

```
feature/<algo> ──commit──▶ pre-commit: Spotless + tests unitarios
               │           commit-msg: Conventional Commits
               │           pre-push:   ./mvnw verify (umbral de cobertura)
               │
               └──PR──▶ develop ──PR──▶ main
                         Build           Build        (check obligatorio para mergear)
                                          │ merge = push a main
                                          ▼
                                       Release: build ─▶ release ─▶ monitoreo
```

## Configuración de GitHub (una vez)

### 1. Crear `develop`

```bash
git push origin main:develop
```

### 2. Proteger `main` y `develop`

*Settings → Branches → Add branch ruleset* (o *Add classic branch protection rule*), una
regla con los patrones `main` y `develop`:

- **Require a pull request before merging** (sin aprobaciones obligatorias si se trabaja
  solo: GitHub no deja aprobar el PR propio).
- **Require status checks to pass** → agregar `Lint, build, tests y SonarCloud` (el job de
  *Build*; aparece en la lista después de su primera corrida en un PR).
- **Block force pushes** y no permitir borrar la rama.
- En rulesets: *Enforcement status* = **Active** y sin *bypass list*, para que también
  aplique al administrador. En la regla clásica: **Do not allow bypassing the above settings**.

### 3. Secretos

Ya configurados en el taller de CD: `SONAR_TOKEN`, `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN`,
`SSH_HOST`, `SSH_USER`, `SSH_PRIVATE_KEY`. Ver
[continuous-delivery.md](continuous-delivery.md#secretos-de-github-settings--secrets-and-variables--actions).

## Guion del video (~4 min)

1. **Repo y ramas (20 s).** README con badges; *Settings → Branches* con `main` y `develop`
   protegidas. Intentar `git push origin main` → rechazado.
2. **Pre-commit (60 s).** En `feature/demo`, desformatear un `.java` y romper un test →
   `git commit` falla en los tests. Arreglar el test → el commit pasa y el archivo queda
   formateado (`git show`).
3. **Build en el PR (60 s).** Push de la rama y PR a `develop`: corre *Build* (spotless,
   compilación, tests, SonarCloud). Mostrar el check verde y en SonarCloud el quality gate y
   el coverage. Pedir un review → se ve la corrida por `review_requested`.
4. **Release (60 s).** PR `develop → main` y merge. En Actions, *Release* con sus 2 jobs:
   `build` → `release` (Docker Hub, SSH, `deploy.sh`). Abrir
   `http://<servidor>:8082/actuator/info` con el sha nuevo.
5. **Monitoreo (40 s).** *Summary* del run con el reporte de `monitor.sh`. Abrir el túnel
   SSH y Dozzle en `http://localhost:8888`: logs en vivo de `bc4-app-1`; hacer un request
   a la API y verlo aparecer; estadísticas de CPU/memoria.
