# Como o Clareira funciona

O Clareira é um executável Swift para macOS. A interface usa SwiftUI e AppKit. O [pacote Swift](../Package.swift) define o executável do aplicativo. A distribuição inclui um segundo executável, opcional, para controlar a ventoinha. O [Mole CLI](https://github.com/tw93/Mole) é instalado separadamente.

## Integração com o Mole

[ClareiraApp.swift](../Sources/Clareira/ClareiraApp.swift) mantém o estado da janela. [Mole.swift](../Sources/Clareira/Mole.swift) identifica o executável, prepara o ambiente do processo e lê suas respostas. A identidade do arquivo é conferida novamente antes de executar comandos. Use somente uma instalação de confiança.

| Recurso | Entrada do Mole | Tratamento pelo Clareira |
| --- | --- | --- |
| Diagnóstico | `mo --version` e componentes locais | Exibe a versão e orienta a instalação. |
| Visão geral | `mo status --json` | Decodifica os dados e desenha os gráficos. |
| Monitor | `bin/status-go --watch` | Mantém até 30 amostras e complementa os dados com sensores locais. |
| Disco | `mo analyze --json` | Mostra a distribuição e permite navegar. A busca dos maiores arquivos é local. |
| Limpeza | `mo clean --dry-run` | Interpreta a prévia e move apenas itens elegíveis e confirmados à Lixeira. |
| Desinstalador | `mo uninstall --list` | Identifica resíduos pela localização e pelo identificador do pacote. |
| Instaladores e otimização | Funções dos scripts internos do Mole | Usa a busca de pacotes e executa as tarefas escolhidas após revisão. |
| Histórico | `~/Library/Logs/mole/operations.log` | Combina o registro do Mole com o histórico de remoções do Clareira. |

A versão de referência é 1.77.0. O formato das prévias, os campos JSON e as funções internas podem mudar. Ao testar versões diferentes, comece por verificações somente de leitura e simulações. Veja os [créditos do projeto original](../CREDITOS.md).

## Primeira abertura e atualizações

[FirstRun.swift](../Sources/Clareira/FirstRun.swift) registra em memória quais avisos já apareceram. Uma nova ativação não repete o mesmo convite. Se o usuário instalar o Homebrew enquanto o Clareira estiver aberto, a mudança permite oferecer o Mole. O app verifica novamente a instalação e o caminho aprovado antes de iniciar o comando.

[Updates.swift](../Sources/Clareira/Updates.swift) executa o Homebrew em segundo plano, sem passar pelo serviço privilegiado. A operação pode acessar a rede. Ao terminar, o app repete o diagnóstico. O caminho escolhido manualmente é guardado nas preferências. Para atualizar o próprio Clareira, abra um novo DMG e substitua o app no Finder.

## Dados e permissões

- O histórico fica em `~/Library/Application Support/Clareira/History` e contém nomes e caminhos originais. Remova dados pessoais de registros e capturas antes de abrir um relato público.
- Algumas pastas podem ficar fora de uma análise por restrições do macOS. A auditoria de início de sessão pode pedir acesso aos Eventos do Sistema.
- A integração de limpeza usa a Lixeira do usuário. As tarefas de otimização que apagam dados permanentemente merecem revisão separada.

## Serviço opcional de ventoinha

O [instalador](../Sources/Clareira/FanInstaller.swift) registra um serviço launchd mediante autorização administrativa. A comunicação por [XPC](../Sources/Clareira/FanIPC.swift) limita as solicitações à consulta do modo e à escolha entre Auto, Resfriar e Máx. O auxiliar verifica a conta e a assinatura do cliente. Uma nova compilação com outra assinatura pode exigir reparo do serviço.

O [controlador](../Scripts/FanHelper.swift) monitora a temperatura, a pressão térmica, a resposta da ventoinha e o prazo de cinco minutos. Alternar entre os modos manuais preserva o prazo. O serviço tenta restaurar Auto ao atingir o limite, perder leituras, perder a conexão ou encontrar uma condição térmica inadequada. Uma interrupção forçada do serviço pode impedir a restauração. O recurso depende de interfaces privadas e tem suporte restrito ao modelo indicado no [guia](GUIA.md#ventoinha).

## Compilar e verificar

Execute os comandos na raiz em um Mac com Swift 6 ou posterior.

```sh
./Scripts/test.sh
./Scripts/build-app.sh
codesign --verify --deep --strict dist/Clareira.app
./Scripts/build-dmg.sh
```

O script de empacotamento gera `dist/<versão>/Clareira.app`, `dist/Clareira-<versão>-<arquitetura>.dmg` e o respectivo arquivo `.sha256`. O script verifica o pacote antes de produzir a imagem. A assinatura local não substitui a assinatura Developer ID nem a notarização.

Para validar alterações, teste a abertura com e sem o Mole, o cancelamento de instalações e as prévias de limpeza. Use arquivos temporários para testar a Lixeira. Os testes automatizados de primeira abertura não acionam a ventoinha nem executam o Homebrew.
