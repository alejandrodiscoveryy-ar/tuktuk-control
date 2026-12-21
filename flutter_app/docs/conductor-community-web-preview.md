# Invitación a la comunidad de conductores en la WebApp

- Alcance: WebApp Conductor. No altera Android, verificación, foto, registro o elegibilidad operativa.
- El aviso en Inicio se habilita solo tras una finalización aprobada por el servidor, si está configurado el piloto en ese momento. «Ahora no» o abrir el enlace lo retira. La preferencia es local a la cuenta y al navegador; no prueba pertenencia al grupo.
- En Más → Comunidad, un conductor elegible conserva acceso al enlace aunque descarte la bienvenida.
- La app solo muestra los cuatro últimos dígitos del número guardado en el perfil de esa misma cuenta. La revisión del número al aprobar ocurre en el grupo.

## Prueba controlada

Usar una cuenta WebApp de prueba. Configurar exclusivamente en su metadata de aplicación administrada por el servidor la propiedad `tuktuk_conductor_group_invite_url` con un enlace de un grupo de prueba de WhatsApp; renovar la sesión para obtener el cambio. El valor no se fija en el repositorio, y sin configuración válida no hay tarjeta. No usar metadata editable por el conductor. No incluir el enlace de producción en la configuración de prueba.

1. Con esa cuenta, entrar con Google y guardar un borrador incompleto. Inicio no debe mostrar invitación.
2. Terminar el alta de prueba y verificar que Inicio muestre el aviso con la terminación del WhatsApp de la ficha.
3. Pulsar «Ahora no», recargar y comprobar que no vuelve a mostrarse para esa cuenta, pero sigue accesible en Más → Comunidad.
4. Abrir el enlace, comprobar que corresponde al grupo de prueba y volver sin solicitar ingreso. La app no debe registrar una afiliación.
5. Cambiar a una cuenta sin configuración y comprobar que no aparece ningún dato de la cuenta anterior ni la invitación. Confirmar que no hay cambio en Android.

El piloto no activa ni verifica solicitudes de ingreso en WhatsApp ni habilita cuentas reales. Antes de un despliegue general, definir cómo se administrará el enlace del grupo oficial de forma centralizada para cuentas elegibles.
