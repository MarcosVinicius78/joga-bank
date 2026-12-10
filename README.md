# Banco Imobiliário Digital

Aplicativo Flutter para gerenciar o dinheiro de partidas de jogos de tabuleiro, com cada participante usando seu próprio Android e sincronização por Wi-Fi local, sem depender de internet.

## O que esta versão entrega

- Criar uma partida no celular anfitrião.
- Configurar nome da partida, quantidade de jogadores e saldo inicial.
- Cadastrar participantes e atribuir uma conta bancária individual.
- Hospedar um servidor WebSocket no celular anfitrião.
- Exibir QR Code contendo endereço local, porta e token temporário da partida.
- Entrar como cliente lendo o QR Code ou digitando o endereço/IP.
- Consultar saldos sincronizados.
- Pagar ao banco, receber do banco e transferir entre jogadores.
- Histórico de movimentações.
- Persistência SQLite no anfitrião.
- Validação de saldo e proteção idempotente contra repetição da mesma operação.
- Clientes reconectam e recebem o estado atual quando voltam à rede.
- Histórico local de partidas, com retomada de partidas ativas e consulta de partidas encerradas.
- Eliminação de jogador preservando saldo, movimentações e estatísticas.
- Encerramento de partida com resumo financeiro, vencedor, duração e total movimentado.
- Central financeira com extratos filtráveis, comprovantes visuais, empréstimos, investimentos, recompensas manuais e patrimônio.
- Solicitações financeiras de clientes são validadas pelo anfitrião e sincronizadas pela autoridade bancária.
- Cada celular recebe uma identidade persistente e precisa ser aprovado pelo anfitrião para ser associado a um jogador.
- O servidor valida, em cada operação, que o celular só atua sobre o jogador associado.
- A última sessão pode ser retomada pela tela inicial; clientes tentam reconectar automaticamente a cada 3 segundos.

## Limitações conscientes do MVP

1. A descoberta do anfitrião é feita pelo QR Code ou endereço IP informado; não há descoberta automática mDNS nesta primeira entrega.
2. O celular anfitrião precisa permanecer ligado e com o aplicativo aberto durante a partida. Se ele fechar, os clientes ficam sem autoridade financeira até o anfitrião reabrir a partida.
3. A conexão é destinada a uma rede Wi-Fi local. O roteador pode funcionar sem acesso à internet. Alguns hotspots Android isolam dispositivos entre si; isso depende do fabricante.
4. A primeira versão não implementa transferência de anfitrião, hipotecas, empréstimos, propriedades, dados ou regras completas de cada edição do jogo.
5. O QR Code contém um token de acesso à partida. Compartilhe-o apenas com os participantes.
6. O QR Code ainda é o segredo de entrada na rede local, mas não concede autorização financeira sozinho: o anfitrião precisa aprovar a associação entre celular e jogador.
7. Este repositório contém o código-fonte. Não inclui APK pré-compilado.

## Requisitos

- Flutter stable (recomendado Flutter 3.24 ou superior).
- Dart compatível com o SDK definido em `pubspec.yaml`.
- Android Studio ou Android SDK para compilar Android.
- Dois ou mais celulares Android na mesma rede Wi-Fi para testar o multiplayer.

## Executar

```bash
flutter doctor
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

Não é necessário executar `build_runner` nesta versão, pois os modelos são escritos manualmente. O comando pode ser ignorado.

## Gerar APK

```bash
flutter build apk --release
```

O APK será criado em:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## Testar em dois celulares

1. Instale e abra o aplicativo nos dois aparelhos.
2. No primeiro, toque em **Criar partida**.
3. Cadastre os jogadores e inicie a partida.
4. O anfitrião mostrará um QR Code.
5. No segundo aparelho, toque em **Entrar por QR Code** e leia o QR Code do anfitrião.
6. O cliente escolherá um jogador, aguardará a aprovação no celular anfitrião e receberá o estado da partida.
7. Para conexão manual, use o IP exibido no anfitrião e a porta `4040`.
8. Se o app for fechado, abra-o novamente e toque em **Retomar última partida**. O celular cliente reutiliza sua associação e tenta reconectar automaticamente.

## Segurança e rede

O servidor escuta na rede local em `0.0.0.0:4040`. O token de sessão é exigido na conexão WebSocket. O app Android precisa da permissão `INTERNET` para sockets locais e `CAMERA` para leitura de QR Code. Não exponha a porta do aplicativo à internet.

## Estrutura

```text
lib/
  main.dart
  app.dart
  models/
    game_state.dart
  data/
    game_database.dart
  services/
    banking_service.dart
    local_server.dart
  screens/
    home_screen.dart
    host_screen.dart
    join_screen.dart
    game_screen.dart
  widgets/
    balance_card.dart
test/
  banking_service_test.dart
```

## Regras financeiras

- Os valores são armazenados em centavos (inteiros), não em `double`.
- O servidor anfitrião é a autoridade da partida.
- Uma operação só é confirmada depois de persistida no SQLite.
- Transferências são atômicas: débito e crédito acontecem na mesma transação SQLite.
- O cliente não altera saldo localmente; ele envia um comando ao anfitrião.
- Cada comando possui um UUID para impedir processamento duplicado.

## Nota sobre a marca

Projeto independente e não oficial. Banco Imobiliário e Monopoly são marcas de seus respectivos titulares. O aplicativo não reproduz tabuleiro, cartas, arte ou conteúdo proprietário.
# joga-bank
