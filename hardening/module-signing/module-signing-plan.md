# Plan de firma de módulos (CONFIG_MODULE_SIG_FORCE=y sin desactivar CONFIG_MODULES)

Objetivo: endurecer la carga de módulos sin poner `CONFIG_MODULES=n` (la
alternativa que sugiere el checker en `tests/kconfig-hardened-check-output.txt:155`).
Con `CONFIG_MODULE_SIG_FORCE=y` el kernel sólo carga módulos firmados por una
clave en la que confía, lo que da una garantía equivalente en la práctica
(sólo código firmado entra al kernel) sin perder NVIDIA, DKMS ni el resto de
módulos del sistema.

Todo lo de este documento se implementa desde
`hardening/module-signing/`; no se modifica ningún otro archivo del repo.

---

## 1. Estado actual de la configuración

`config/config-7.0.14-hardened`:

| Opción | Valor actual | Línea | Significado |
|---|---|---|---|
| `CONFIG_MODULES` | `y` | `config/config-7.0.14-hardened:1058` | Los módulos están habilitados |
| `CONFIG_MODULE_SIG` | `y` | `:1071` | El kernel soporta verificación de firmas |
| `CONFIG_MODULE_SIG_FORCE` | *no set* | `:1072` | **Hoy no se exige firma**: un módulo sin firmar carga con taint |
| `CONFIG_MODULE_SIG_ALL` | `y` | `:1073` | Todos los módulos in-tree se firman al compilar |
| `CONFIG_MODULE_SIG_SHA512` | `y` | `:1076` | Algoritmo de hash de la firma |
| `CONFIG_MODULE_SIG_HASH` | `"sha512"` | `:1080` | Idem, valor que usa el build |
| `CONFIG_MODULE_COMPRESS` / `_ZSTD` | `y` / `y` | `:1081`, `:1084` | `modules_install` puede comprimir con zstd |
| `CONFIG_MODULE_SIG_KEY` | `"certs/signing_key.pem"` | `:12575` | Clave de firma (valor por defecto = autogenerada) |
| `CONFIG_MODULE_SIG_KEY_TYPE_RSA` | `y` | `:12576` | Clave RSA |
| `CONFIG_SYSTEM_TRUSTED_KEYS` | `""` | `:12579` | No hay certs extra de confianza |

Checker (`tests/kconfig-hardened-check-output.txt`):

- `:90` `CONFIG_MODULE_SIG_FORCE` → `FAIL: "is not set"` (esto es lo que arreglamos).
- `:155` `CONFIG_MODULES` → recomienda `is not set` (lo rechazamos: NVIDIA y DKMS lo necesitan).
- `:87-89` `MODULE_SIG`, `MODULE_SIG_ALL`, `MODULE_SIG_SHA512` ya están `OK`.

### Hallazgos importantes (no sólo la config)

1. **Los módulos instalados no tienen firma.** `modinfo -F signature` devuelve
   vacío tanto para módulos in-tree (p. ej.
   `/lib/modules/7.0.14-opencode-hardened/kernel/drivers/video/fbdev/nvidia/nvidiafb.ko`)
   como para los de DKMS (`.../updates/dkms/nvidia.ko`). La causa casi segura es
   `scripts/05-install.sh:21`:

   ```bash
   find "/lib/modules/$KREL" -name '*.ko' -print0 | xargs -0 -r strip --strip-debug
   ```

   `strip` reconstruye el ELF a partir de las secciones y **descarta la firma
   PKCS#7 que el kernel agrega al final del archivo** (verificado en esta PC:
   descomprimir un `.ko.zst` firmado de Ubuntu, comprobar `modinfo -F signer`,
   pasar `strip --strip-debug` y volver a comprobar → la firma desaparece).
   Si se pone `FORCE=y` sin corregir esto, **el kernel no podrá cargar ningún
   módulo**, ni siquiera los de almacenamiento del initramfs: no arranca.
   `sign-modules.sh` re-firma después del `strip`, que es la solución sin tocar
   `05-install.sh`.

2. **La clave privada del kernel instalado ya no existe.** El árbol de build era
   `/tmp/opencode/ksrc/linux-7.0.14` (`/lib/modules/7.0.14-opencode-hardened/build`
   es un symlink colgante) y no se encontró ningún `signing_key.pem` en el
   sistema de archivos del usuario. La parte pública está embebida en el kernel
   instalado, pero sin la privada no se puede firmar nada que ese kernel acepte.
   **Conclusión: para activar `FORCE=y` hay que recompilar con una clave del
   proyecto**, no alcanza con firmar los módulos actuales.

3. **Secure Boot está deshabilitado** (`mokutil --sb-state` → `SecureBoot
   disabled`, `Platform is in Setup Mode`), así que no hace falta MOK.

4. El árbol de DKMS de NVIDIA (580.196.07) tiene 5 módulos: `nvidia`,
   `nvidia-modeset`, `nvidia-drm`, `nvidia-uvm`, `nvidia-peermem`.

---

## 2. Configuración objetivo (Kconfig exacto)

```kconfig
CONFIG_MODULES=y                      # se mantiene: NVIDIA/DKMS lo requieren
CONFIG_MODULE_SIG=y
CONFIG_MODULE_SIG_FORCE=y              # cambio clave: rechaza módulos no firmados
CONFIG_MODULE_SIG_ALL=y
CONFIG_MODULE_SIG_SHA512=y
CONFIG_MODULE_SIG_HASH="sha512"
CONFIG_MODULE_SIG_KEY="certs/module-signing.pem"
CONFIG_MODULE_SIG_KEY_TYPE_RSA=y
CONFIG_SYSTEM_TRUSTED_KEYS=""
```

Notas:

- `CONFIG_MODULE_SIG_FORCE` es un bool con prompt (depende de `MODULES` y
  `MODULE_SIG`); en la config actual está en `:1072` como `# ... is not set`.
- Con `FORCE=y` el parámetro de arranque `module.sig_enforce=0` **no** lo
  desactiva: el parámetro sólo puede activar la exigencia cuando la config no
  la trae. No hay bypass en runtime.
- `CONFIG_MODULES=n` (alternativa del checker) haría imposible cargar NVIDIA.
  `FORCE=y` da la propiedad que importa (no entra código de módulo no firmado)
  sin romper el hardware.
- Cómo aplicarlo (desde el árbol del kernel, tras copiar la config):

  ```bash
  scripts/config --file .config -e MODULE_SIG -e MODULE_SIG_FORCE \
      -e MODULE_SIG_ALL -e MODULE_SIG_SHA512 --set-str MODULE_SIG_HASH sha512 \
      --set-str MODULE_SIG_KEY certs/module-signing.pem
  make olddefconfig
  ```

  (o editar las líneas a mano). `LOCKDOWN` no cambia: `CONFIG_SECURITY_LOCKDOWN_LSM=y`
  en `:12224` y `CONFIG_LOCK_DOWN_KERNEL_FORCE_NONE=y` en `:12226`.

---

## 3. Clave de firma

### 3.1 Generación (RSA 4096, SHA-512, 100 años)

```bash
cd hardening/module-signing
mkdir -p keys && chmod 700 keys
openssl req -new -x509 -newkey rsa:4096 -sha512 -days 36500 -nodes \
    -subj "/CN=hardened-linux-kernel module signing key" \
    -keyout keys/module-signing.key \
    -out    keys/module-signing.crt
chmod 600 keys/module-signing.key
chmod 644 keys/module-signing.crt
# PEM combinado que espera CONFIG_MODULE_SIG_KEY (clave + certificado):
cat keys/module-signing.key keys/module-signing.crt > keys/module-signing.pem
chmod 600 keys/module-signing.pem
```

- `CONFIG_MODULE_SIG_KEY` apunta a un archivo PEM que debe contener **la clave
  privada y el certificado**. `certs/Makefile` de 7.0 extrae el X.509 del mismo
  archivo con `scripts/extract-cert` (ver
  `/usr/src/linux-headers-7.0.0-44-generic/certs/Makefile:43-77`); el
  `signing_key.pem` autogenerado del kernel también es un PEM combinado.
- El certificado puede ser PEM o DER; la clave privada debe ser PEM.
- **No apuntar `CONFIG_MODULE_SIG_KEY` a esta carpeta del repo**: la ruta
  contiene espacios (`Proyecto predeterminado`) y Kbuild no los soporta bien.
  Copiar el PEM al árbol del kernel antes de compilar:

  ```bash
  cp keys/module-signing.pem /ruta/al/linux-7.0.14/certs/module-signing.pem
  chmod 600 /ruta/al/linux-7.0.14/certs/module-signing.pem
  ```

- **Backup**: guardar `keys/` fuera de línea. Si se pierde la clave privada
  hay que recompilar y reinstalar el kernel entero para poder volver a firmar
  módulos. `keys/` está en `.gitignore` (nunca commitear la privada).

### 3.2 Verificación de la clave

```bash
openssl rsa -in keys/module-signing.key -check -noout
openssl x509 -in keys/module-signing.crt -noout -subject -dates -fingerprint -sha256
```

---

## 4. Firma de módulos in-tree (kernel)

Con `CONFIG_MODULE_SIG_ALL=y`, `make modules` firma automáticamente cada `.ko`
con `CONFIG_MODULE_SIG_KEY` usando `scripts/sign-file`. No hay paso manual.

- **Cambiar la clave obliga a recompilar los módulos.** Si se reemplaza el PEM
  después de un build, `make` no re-firma los `.ko` existentes (no todos
  dependen del certificado). Hacer `make clean` (o borrar los `.ko`) y
  reconstruir.
- Verificación después del build:

  ```bash
  modinfo -F signer    <ruta>/foo.ko   # debe mostrar el CN del proyecto
  modinfo -F signature <ruta>/foo.ko   # debe devolver hex no vacío
  ```

---

## 5. Instalación: el orden es crítico

`scripts/05-install.sh` hace hoy: `modules_install` (`:20`) → `strip` (`:21`)
→ `dkms install` (`:31`) → `update-initramfs` (`:33`) → `update-grub`.

Los dos pasos que invalidan firmas (`strip`, DKMS) ocurren **antes** de
`update-initramfs`, así que el initramfs se genera con módulos sin firmar.
Secuencia correcta (sin modificar `05-install.sh`, usando este directorio):

```bash
# 1) instalar el kernel y módulos como siempre
sudo ./scripts/05-install.sh

# 2) firmar TODO el árbol (in-tree + DKMS) y regenerar el initramfs
sudo ./hardening/module-signing/sign-modules.sh \
    -k 7.0.14-opencode-hardened -i
```

`sign-modules.sh -i` corre `update-initramfs -u -k <release>` al final, de modo
que las copias firmadas son las que se copian al initramfs. Si se prefiere
arreglar la causa, en el futuro se puede quitar el `strip` de `05-install.sh` o
moverlo antes de `modules_install`; mientras tanto el script cubre el caso.

Requisito: no reiniciar al kernel `FORCE=y` hasta que el paso 2 termine bien.
El kernel stock sigue siendo el default de GRUB (ver rollback), así que un
error no deja el sistema inutilizable.

---

## 6. Firma de módulos out-of-tree: DKMS / NVIDIA

DKMS compila NVIDIA **después** del build del kernel; sus módulos nunca se firman
solos. Bajo `FORCE=y`, si NVIDIA no está firmado no hay driver: sin gráficos.

Módulos de NVIDIA en este sistema: `/lib/modules/7.0.14-opencode-hardened/updates/dkms/{nvidia,nvidia-modeset,nvidia-drm,nvidia-uvm,nvidia-peermem}.ko`.

### 6.1 Hook post-build (entregable: `dkms-sign-hook.sh`)

DKMS 3.0.11 ejecuta `POST_BUILD` con cwd = `/var/lib/dkms/<módulo>/<versión>/build`
y expande `$kernelver` al construir el comando. Instalación:

```bash
# el hook tiene que estar dentro del árbol de build de DKMS
sudo install -m 755 dkms-sign-hook.sh /usr/src/nvidia-580.196.07/dkms-sign-hook.sh

# override persistente de dkms.conf (no se toca el dkms.conf del paquete)
echo 'POST_BUILD="dkms-sign-hook.sh $kernelver"' | sudo tee /etc/dkms/nvidia.conf
```

- DKMS copia el source tree (`/usr/src/nvidia-<ver>`) al build dir antes de
  compilar, así que el hook llega al build.
- `/etc/dkms/nvidia.conf` se lee como override de `dkms.conf`
  (`/usr/sbin/dkms:483-496`), por lo que sobrevive a cambios del paquete.
- Limitación honesta: al actualizar NVIDIA a otra versión, el directorio
  `/usr/src/nvidia-<nueva>` no tendrá el hook. Hay que volver a instalarlo (o
  usar alguna de las alternativas de 6.2).
- El hook falla a propósito si el kernel exige firmas y no pudo firmar nada
  (`STRICT=auto`): mejor que `dkms build` falle que arrancar sin gráficos.

### 6.2 Alternativas más persistentes

1. **Firma nativa de DKMS** en `/etc/dkms/framework.conf` (soporte oficial de
   DKMS 3.0.11, `sign_file`/`mok_signing_key`/`mok_certificate`):
   ```ini
   sign_file="/lib/modules/$kernelver/build/scripts/sign-file"
   mok_signing_key="/ruta/al/hardening/module-signing/keys/module-signing.key"
   mok_certificate="/ruta/al/hardening/module-signing/keys/module-signing.crt"
   ```
   (DKMS firma al instalar, con nuestra clave; los nombres `mok_*` son
   históricos y aceptan cualquier clave.)
2. **Hook de instalación de kernel** (`/etc/kernel/postinst.d/zz-sign-modules`)
   que llame a `sign-modules.sh -k "$1" -i` después de DKMS e initramfs.

Se puede usar el hook de 6.1 y alguna de estas como red de seguridad.

### 6.3 Rebuild de NVIDIA: qué pasa

Cada `dkms install` / actualización de nvidia regenera los `.ko` sin firma.
Con el hook instalado se firman en el `POST_BUILD`; después `dkms install` los
copia a `/lib/modules/<ver>/updates/dkms`. Si además corre `05-install.sh`, el
`strip` de `:21` vuelve a borrar la firma: por eso el paso final siempre debe
ser `sign-modules.sh` antes de `update-initramfs`.

Verificación:

```bash
sudo dkms build nvidia/580.196.07 -k 7.0.14-opencode-hardened
modinfo -F signer /lib/modules/7.0.14-opencode-hardened/updates/dkms/nvidia.ko
lsmod | grep nvidia
```

---

## 7. Secure Boot

- Estado actual: **deshabilitado** (`mokutil --sb-state`: `SecureBoot disabled`,
  `Platform is in Setup Mode`). No hace falta MOK ni `mokutil --import`: la
  clave que el kernel confía es la compilada (`CONFIG_MODULE_SIG_KEY`), no una
  MOK.
- Existe un MOK en `/var/lib/shim-signed/mok/` pero es irrelevante acá: sin
  Secure Boot no se carga al keyring de plataforma.
- Si algún día se habilita Secure Boot: el kernel mismo deberá estar firmado por
  una clave confiable (shim/GRUB) y `lockdown` pasará a modo *integrity*, que
  exige firmas válidas incluso con `FORCE=n`. Nuestros módulos firmados con la
  clave del proyecto siguen siendo aceptados porque esa clave está embebida en
  el kernel.

---

## 8. Verificación

```bash
# estática, por módulo
modinfo -F signer    /lib/modules/$(uname -r)/kernel/.../foo.ko
modinfo -F signature /lib/modules/$(uname -r)/kernel/.../foo.ko

# idempotencia (segunda corrida debe decir "skipped")
sudo ./sign-modules.sh -k 7.0.14-opencode-hardened -n

# runtime
dmesg | grep -iE 'module verification|Loading of unsigned module|PKCS#7'
cat /proc/sys/kernel/tainted          # bit 12 (4096) = módulo no firmado
cat /proc/keys | grep -i asymmetric   # clave de firma en el keyring del kernel

# prueba negativa: un módulo sin firmar debe ser rechazado
sudo modprobe <modulo_sin_firma>      # -> "Loading of unsigned module is rejected"

# prueba positiva
sudo modprobe nvidia && lsmod | grep nvidia
```

Antes de instalar en el sistema real, arrancar el kernel nuevo en QEMU con
`scripts/04-test-qemu.sh` y confirmar que no hay rechazos de módulos.

---

## 9. Riesgos y mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| `FORCE=y` y módulos sin firma (por `strip` o DKMS) | Ningún módulo carga; initramfs sin drivers: **no arranca** | Firmar después de `strip`/DKMS y antes de `update-initramfs`; probar en QEMU |
| NVIDIA sin firmar | Sin gráficos (X/Wayland caen a llvmpipe o fallan) | Hook DKMS + verificación `modinfo -F signer` |
| Pérdida de la clave privada | No se pueden firmar más módulos; hay que recompilar y reinstalar el kernel | Backup offline de `keys/`; documentar fingerprint |
| Robo de la clave privada | Un atacante puede firmar módulos maliciosos | `chmod 600`, dueño root, nunca en git, backup cifrado |
| Actualización de NVIDIA/DKMS regenera módulos sin firma | Gráficos rotos en el próximo boot | Hook persistente + alternativa `framework.conf` + `sign-modules.sh` |
| Ruta del repo con espacios | Kbuild rompe si `CONFIG_MODULE_SIG_KEY` apunta al repo | Copiar el PEM a `certs/` del árbol del kernel |
| Rotación de clave sin rebuild completo | Firmas viejas en módulos ya compilados; el kernel confía en la nueva | `make clean` y rebuild tras cambiar la clave |
| Módulos comprimidos (`.ko.zst`) | `sign-file` sólo trabaja con ELF sin comprimir | `sign-modules.sh` descomprime, firma y recomprime |
| `strip` de `05-install.sh:21` | Borra firmas (comprobado) | `sign-modules.sh` al final del flujo |
| `module.sig_enforce=0` | No desactiva `FORCE=y` | Rollback sólo con otro kernel/rebuild |

---

## 10. Rollback

1. **Arranque**: el kernel stock sigue siendo el default de GRUB
   (`GRUB_DEFAULT=saved`; `05-install.sh` deja `saved_entry` apuntando al kernel
   anterior). Elegir "Advanced options" → kernel stock.
2. **No se puede desactivar `FORCE` en runtime** (el parámetro sólo activa).
   Para volver a `FORCE=n` hay que recompilar y reinstalar, o arrancar el kernel
   stock.
3. **Restaurar la config anterior**: `git -C <repo> checkout --
   config/config-7.0.14-hardened` (o editar `:1072` a `# CONFIG_MODULE_SIG_FORCE
   is not set`), rebuild completo e instalación.
4. **Backups de instalación**: `05-install.sh` guarda GRUB y `/etc/default/grub`
   en `/var/backups/kernel-backup-<fecha>/`.
5. **DKMS**: `sudo dkms remove nvidia/580.196.07 -k <release>` y reinstalar si
   quedó un estado raro (`dkms status` ya muestra warnings de "Diff between
   built and installed module").
6. **Initramfs**: si se rompió, regenerar desde el kernel stock con
   `sudo update-initramfs -u -k <release>` (o `-c`).

---

## 11. Archivos de este directorio

| Archivo | Rol |
|---|---|
| `module-signing-plan.md` | Este plan (diseño, configuración, riesgos, rollback) |
| `sign-modules.sh` | Firma y verifica todos los módulos de `/lib/modules/<ver>` (idempotente) |
| `dkms-sign-hook.sh` | Hook `POST_BUILD` de DKMS para firmar NVIDIA tras cada rebuild |
| `README.md` | Resumen en inglés |
| `.gitignore` | Excluye `keys/` (clave privada) |
