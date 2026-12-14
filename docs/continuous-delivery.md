# Continuous Delivery — BC4 (ms-production-packaging)

Aplicación del taller de Continuous Delivery del módulo 6 al microservicio BC4. El ciclo
sigue al de [Continuous Integration](continuous-integration.md): cuando el CI termina en
PR aprobado y mergeado a `main`, el workflow **Release** compila y prueba de nuevo, publica la
imagen en Docker Hub, llama por SSH a un script en el servidor que actualiza y relanza los
contenedores, y deja el resultado del monitoreo post-release en el run (ver
[monitoreo.md](monitoreo.md)).

## Flujo

```
feature/* ──PR──▶ develop ──PR──▶ main          (main y develop protegidas: solo por PR)
              │                │
              ▼                ▼
Build (.github/workflows/build.yml)   spotless → verify + JaCoCo → integración → SonarCloud
                                      (check obligatorio para mergear)
merge a main = push a main
   │
   ▼
Release (.github/workflows/release.yml)
   ├─ build     ./mvnw verify (compilación + unitarias + JaCoCo) → integración → SonarCloud
   └─ release   (needs: build)
                docker build (Dockerfile multi-stage) → Docker Hub
                   luisstrongest/ms-production-packaging:<sha corto> y :latest
                scp deploy/ → servidor
                ssh → bash ~/bc4/deploy.sh <sha corto>
                       docker compose pull + up -d   (app, db y Dozzle)
                       espera /actuator/health = UP (si no, exit 1)
                curl http://<servidor>:8082/actuator/info  → debe mostrar <sha corto>
                ssh → bash ~/bc4/monitor.sh 60  → estado, consumo y logs en el Summary
```

| Taller del docente (.NET) | BC4 (Java) |
| :------------------------ | :--------- |
| Harbor como registro de imágenes | Docker Hub (`luisstrongest/ms-production-packaging`) |
| `docker build` de API y cliente React | `docker build` del Dockerfile multi-stage de Maven |
| `appleboy/ssh-action` → `deploy.sh` con `IMAGE_TAG` | Igual, más `appleboy/scp-action` para copiar `deploy/` |
| Compose con Postgres + API + cliente | Compose con Postgres + API (BC4 no tiene frontend) |
| Cambio de título en el front como evidencia | `/actuator/info` muestra la versión y la hora del deploy |

Los tests corren en el job `build` del propio Release; `release` depende de él (`needs`) y
el Dockerfile compila con `-DskipTests`.

## Archivos

| Archivo | Rol |
| :------ | :-- |
| `.github/workflows/release.yml` | Pipeline de release (jobs `build` y `release`, verificación desde internet y monitoreo) |
| `deploy/docker-compose.prod.yml` | Producción: imagen publicada (sin `build:`), Postgres con volumen persistente y sin puertos públicos |
| `deploy/deploy.sh` | Script del servidor: `pull`, `up -d`, espera de salud, limpieza de imágenes viejas de BC4 |
| `deploy/monitor.sh` | Monitoreo post-release: observa la app 60 s y reporta estado, consumo, errores y logs |
| `deploy/.env.example` | Plantilla del `.env` del servidor (el real nunca se versiona) |
| `.gitattributes` | Fuerza LF en `*.sh`: con CRLF, bash falla en Linux |

## La máquina

VPS Ubuntu 24.04 compartido con otros proyectos, por eso el deploy está **aislado**:

- Usuario `deployer` sin contraseña, sin `sudo` y **fuera del grupo `docker`**. Entra solo
  con una llave ed25519 dedicada a GitHub Actions.
- **Docker rootless**: `deployer` tiene su propio daemon (`dockerd-rootless-setuptool.sh`,
  `loginctl enable-linger`). No ve ni puede tocar los contenedores del resto del servidor;
  si la llave de Actions se filtrara, el daño queda acotado a BC4.
- `deploy.sh` fija `DOCKER_HOST` al socket rootless porque la sesión SSH de Actions no lee
  `~/.bashrc`.
- Firewall `ufw`: se abrió solo `8082/tcp`. Con Docker rootless los puertos publicados sí
  pasan por ufw (con Docker normal, no).
- Carpeta `/home/deployer/bc4/` con el `.env` (permisos `600`); el compose y el script los
  copia el workflow en cada deploy, así el repo es la única fuente de verdad.

## Secretos de GitHub (Settings → Secrets and variables → Actions)

| Secreto | Valor |
| :------ | :---- |
| `DOCKERHUB_USERNAME` | Usuario de Docker Hub |
| `DOCKERHUB_TOKEN` | Personal access token de Docker Hub (*Read & Write*), no la contraseña |
| `SSH_HOST` | IP pública del servidor |
| `SSH_USER` | `deployer` |
| `SSH_PRIVATE_KEY` | Llave privada ed25519 sin passphrase (formato OpenSSH) |
| `SSH_PORT` | Opcional; 22 por defecto |

## Operación

- **Release normal:** merge de un PR a `main` → Release, sin intervención.
- **Rollback:** por SSH, `bash ~/bc4/deploy.sh <sha anterior>`. En el servidor se conservan
  las 3 imágenes más recientes de BC4 (y todas las etiquetas siguen en Docker Hub).
- **A mano en el servidor:** `bash ~/bc4/deploy.sh <sha>`; la última versión desplegada
  queda en `~/bc4/.ultimo-despliegue`.
- **Ver qué versión corre:** `curl http://<servidor>:8082/actuator/info`
  → `{"app":{"version":"<sha>","deployed":{"at":"..."}}}`.

## Decisiones

- **Compilar en Actions y no en el servidor.** En la clase se vio primero la variante
  `git pull` + `docker compose up --build` en la máquina, que el docente llamó "la forma más
  arcaica": duplica la compilación del CI y consume la RAM del servidor. Aquí el servidor
  solo descarga la imagen ya probada.
- **La etiqueta es el sha del commit**, no `latest`: cada deploy es trazable al commit que
  validó el CI y se puede volver a una versión anterior por su etiqueta.
- **Un deploy a la vez** (`concurrency: release-produccion`), sin cancelar el que está en curso.
- **La limpieza solo toca imágenes de BC4**: un `docker image prune` global en un servidor
  compartido borraría imágenes de otros proyectos.

## Probado en local antes del servidor

Igual que en la clase, el compose de producción se probó primero en local con imágenes ya
publicadas: deploy inicial sano, `/actuator/info` con la versión, un deploy con una etiqueta
inexistente que termina en error sin tocar la versión en curso, y un segundo deploy que
cambia la versión conservando los datos de Postgres.

## Prueba de despliegue continuo para demostracion en video

Aca comienza la grabacion