# Configuração Android

No projeto gerado pelo Flutter, confirme em `android/app/src/main/AndroidManifest.xml` que existem as permissões:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.CAMERA" />
```

Dentro de `<application>`, para permitir sockets HTTP/WebSocket locais durante o MVP, configure:

```xml
android:usesCleartextTraffic="true"
```

A permissão de câmera deve ser solicitada em tempo de execução pelo plugin `mobile_scanner`.

Não publique nem exponha a porta 4040 fora da rede local. Para uma versão de produção, recomenda-se restringir o tráfego à rede local, reforçar a autenticação e usar um protocolo de pareamento mais robusto.
