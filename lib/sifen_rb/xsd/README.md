# XSD oficiales de SIFEN (v150)

Copia local de los esquemas publicados por la DNIT en `https://ekuatia.set.gov.py/sifen/xsd/`
(Manual Técnico v150), para validar el XML de cada DE **antes** de firmarlo y transmitirlo,
sin depender de la red. Los archivos son los originales; el único cambio es que los
`schemaLocation` apuntan a archivos de esta carpeta en vez de a URLs `https://`.

Descargados el 2026-10-22. Si la DNIT publica una versión nueva (nota técnica o manual), reemplazar
los archivos y volver a correr `bundle exec rspec`.

Eventos (2026-10-29): `siRecepEvento_v150.xsd`, `WS_SiRecepEvento_v150.xsd`, `Evento_v150.xsd`,
`Evento_Types_v150.xsd` y `protProcesEventos_v141.xsd`, con el mismo cambio de `schemaLocation`.
`SifenRb::SchemaValidator::EVENT_SCHEMA_PATH` valida un `<gGroupGesEve>`.

Lotes (2026-10-31): `WS_SiRecepLoteDE_v141.xsd` (recepción asíncrona de lote: `rEnvioLote` / `rResEnviLoteDe`) y
`WS_SiConsLote_v141.xsd` (consulta de lote: `rEnviConsLoteDe` / `rResEnviConsLoteDe`), con sus tipos
`FE_Types_v141.xsd` y `SIFEN_Types_v141.xsd`. La DNIT no publica una versión v150 de estos mensajes.
No hay XSD del contenido del `.zip` (`rLoteDE`): se arma según el manual y no se puede validar localmente.

Consulta de RUC (2026-11-02): `WS_SiConsRUC_v141.xsd` (`rEnviConsRUC` / `rResEnviConsRUC`, con `<xContRUC>`: `dRUCCons`, `dRazCons`,
`dCodEstCons`, `dDesEstCons`, `dRUCFactElec`), con los tipos `FE_Types_v141.xsd` y `SIFEN_Types_v141.xsd`. No hay v150 publicada
(la URL responde 404). El XSD solo da la estructura: los códigos de resultado (0500, 0501, 0502) siguen sin verificarse contra SIFEN.
`SifenRb::SchemaValidator::RUC_QUERY_SCHEMA_PATH`.
