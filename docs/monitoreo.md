# Monitoreo del servidor de producción — BC4

Después de cada release hay dos niveles de monitoreo:

1. **Automático, dentro del pipeline:** el último paso del job `release` ejecuta
   `deploy/monitor.sh` por SSH. Observa la app 60 s y deja en el *Summary* del run el estado
   de los contenedores, su consumo de CPU/memoria, el `/actuator/health`, las líneas `ERROR`
   del log desde el arranque y los últimos logs. Si la app no está `healthy`, se reinició o
   logueó `ERROR`, el job queda en **rojo**.
2. **Continuo, en el servidor:** [Dozzle](https://dozzle.dev), un visor web de logs de Docker
   en tiempo real (con búsqueda, filtros por nivel y gráficas de CPU/memoria por contenedor).
   Lo levanta el mismo `docker-compose.prod.yml` en cada release.

## Por qué Dozzle

- Es **un solo contenedor** liviano (~10 MB de RAM) que lee los logs del socket de Docker: no
  hay que instalar agentes, base de datos ni cambiar cómo loguea la app.
- El servidor es **compartido**. Dozzle monta el socket del Docker *rootless* de `deployer`
  en **solo lectura**, así que solo ve los contenedores de BC4 (`bc4-app-1`, `bc4-db-1`,
  `bc4-dozzle-1`) y nunca los del otro proyecto.
- Prometheus + Grafana dan métricas más ricas, pero son 2-3 contenedores más y bastante RAM
  en una máquina que ya corre otro stack. Para este alcance ("aunque sea solamente logs"),
  Dozzle es suficiente y más simple de operar.

## Seguridad

- Escucha **solo en `127.0.0.1:8888`** del servidor: no se abre ningún puerto en `ufw` ni
  en el firewall del proveedor, y los logs no quedan expuestos a internet.
- Se entra con un **túnel SSH** usando la cuenta `deployer`; quien no tiene la llave SSH no
  ve nada.
- Las *actions* (reiniciar/detener contenedores) y la *shell* de Dozzle están
  **desactivadas**: es solo para mirar. Tampoco envía analíticas ni consulta actualizaciones.
- La versión está fijada (`amir20/dozzle:v11.6.2`); se actualiza a propósito, con un PR.

## Cómo abrirlo

Desde la PC (PowerShell o Git Bash), con la llave del servidor:

```bash
ssh -i ~/.ssh/<llave> -N -L 8888:127.0.0.1:8888 deployer@<ip-del-servidor>
```

Dejar esa terminal abierta y entrar a **http://localhost:8888**. `-N` abre solo el túnel,
sin shell.

Qué mirar:

- `bc4-app-1`: logs de Spring Boot en vivo. El buscador filtra por texto (p. ej. `ERROR`
  o un id de orden) y el selector de nivel deja ver solo `WARN`/`ERROR`.
- La pestaña de estadísticas de cada contenedor muestra CPU y memoria en tiempo real.
- `bc4-db-1`: logs de PostgreSQL (conexiones, checkpoints).

## Monitoreo a mano, sin navegador

```bash
ssh deployer@<ip-del-servidor>
bash ~/bc4/monitor.sh 30                        # el mismo reporte del pipeline, 30 s de ventana
cd ~/bc4 && docker compose -f docker-compose.prod.yml logs -f app   # logs en vivo
```

## Archivos

| Archivo | Rol |
| :------ | :-- |
| `deploy/docker-compose.prod.yml` | Servicio `dozzle` junto a `app` y `db` |
| `deploy/deploy.sh` | Exporta `DOCKER_SOCK` (socket rootless) y avisa si Dozzle no quedó corriendo |
| `deploy/monitor.sh` | Reporte post-release (lo llama el workflow, sirve también a mano) |
| `.github/workflows/release.yml` | Pasos *Monitoreo post-release* y *Reporte de monitoreo en el Summary* |
