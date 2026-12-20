# Piloto privado del recordatorio de foto

El aviso de Inicio está apagado por defecto. Solo se muestra si la sesión
actual corresponde al perfil cargado y su `app_metadata` contiene
`tuktuk_driver_photo_reminder_pilot: true` como booleano. Es una opción de
presentación, no concede permisos ni altera el proceso de registro. No añade
consultas: reutiliza los datos de la sesión y el perfil.

La publicación del código no activa el piloto. Si se decide validarlo en la
WebApp con una cuenta real, un operador autorizado debe verificar primero la
cuenta exacta y activar únicamente ese atributo en sus metadatos gestionados
por Auth, preservando los demás. No guardar identificadores de cuentas en
GitHub. La sesión debe renovarse (o volverse a iniciar) para recibir el cambio.
Mantener el flujo normal de Google y no compartir credenciales.

Entra en Inicio con la cuenta autorizada. El aviso solo debe salir si tiene
perfil de conductor y le falta una foto registrada. En otra cuenta y tras
cerrar sesión no debe aparecer. Comprueba que «Subir foto» abre el flujo
privado de la cuenta. Para probar cierre del aviso al guardar, usa un perfil
de prueba sin foto; no borres ni reemplaces una foto real para forzar el caso.
Después del piloto, retirar solo el atributo y renovar la sesión de prueba.
