# QuietRadianes

Aplicación para Windows que envía a la DIAN, desde EmpreSis, los eventos 030 (acuse de recibo), 032 (recibo del bien) y 033 (aceptación expresa) de las facturas de compra que se descargaron de la DIAN.

**Un evento enviado no se puede deshacer.** El 032 y el 033 declaran que la mercancía se recibió y que la factura se acepta. Todo lo que aparezca en la lista se envía al confirmar.

## Instalar

1. Descarga `QuietRadianes-Instalar.exe` de la [última versión](https://github.com/Quiet115/QuietRadianes/releases/latest) y ábrelo.
2. Si Windows muestra *Windows protegió su PC*, pulsa **Más información** y **Ejecutar de todas formas**. Sale porque el programa no está firmado.
3. Responde **Sí**. No pide permisos de administrador y deja el icono **QuietRadianes** en el escritorio.

Si el antivirus no deja usar el `.exe`, descarga el ZIP de la misma página, extráelo completo y abre `Instalar.bat`.

Se instala en el equipo donde está abierto EmpreSis.

## Usar

1. Pon en la carpeta de los radianes los ZIP descargados de la DIAN (se llaman como su CUFE).
2. Abre EmpreSis en *Entrada y Edición de Mercancía*, pestaña *Eventos Electrónicos RADIAN*.
3. Abre QuietRadianes, revisa la lista y pulsa **Enviar**. Confirma una sola vez por tanda.

Mientras trabaja no uses EmpreSis ni minimices la conexión remota. Para parar, pulsa **Detener** o deja pulsada la tecla Esc: se detiene antes del siguiente envío.

Las facturas completas pasan a la subcarpeta `RADIAN HECHOS`. **Ver resultados** abre el registro y las capturas tomadas antes de cada envío.

Si EmpreSis pregunta *¿Desea Generar una nueva Entrada por Compras?*, la aplicación responde siempre **No**. Si un evento falla (*FIRMADO-ENVIADO-FALLIDO*), cierra el aviso, deja esa factura en la carpeta y sigue con las demás y la reintenta una vez al final; si fallan tres seguidas, se detiene.

Antes de aceptar cada evento, el programa lee en pantalla el número de la factura y el código del evento. Si no coinciden o aparece una ventana que no conoce, cancela y no envía.

## Capturas

Antes de cada evento el programa guarda una captura en `resultados`. Las de facturas que quedaron completas se borran solas a los 30 días; las de avisos y fallos, a los 90.

## Si EmpreSis no acepta un archivo

Si EmpreSis avisa «Archivo no válido como Factura Electrónica», el programa le da Aceptar, **no lo reintenta**, mueve ese ZIP a la subcarpeta `RADIAN NO VALIDOS` de la carpeta de radianes y sigue con las demás. Queda anotado en el informe ("No válida"), sin alarma.

## Si algo no funciona en un equipo

Con EmpreSis abierto, pulsa **Comprobar EmpreSis**: mira la pantalla sin pulsar nada y dice si el programa ve sus botones. Deja el informe `diagnostico.txt` y la imagen `diagnostico-formulario.png` en **Ver resultados**.

## Actualizar

Arriba a la derecha está **Buscar actualizaciones**; cuando hay una versión nueva, ese enlace lo dice. Nada se actualiza sin pulsarlo.

## Desinstalar

Configuración de Windows, *Aplicaciones instaladas*, **QuietRadianes**. El registro de lo enviado se conserva en `%LOCALAPPDATA%\QuietRadianes\resultados`.

## Requisitos

Windows 10 u 11, Windows PowerShell 5.1 y el reconocimiento de texto en español de Windows (viene con el idioma).

Es una herramienta independiente: no es de la DIAN ni de los fabricantes de EmpreSis. Los resultados contienen datos de tus proveedores; no los publiques.
