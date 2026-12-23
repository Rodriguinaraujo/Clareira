# Clareira

**Português** · [English](README.en.md)

**Manutenção e monitoramento do macOS em português e inglês**, com uma interface nativa em SwiftUI para o [Mole CLI](https://github.com/tw93/Mole). O Clareira é um projeto independente. O aplicativo gráfico oficial do Mole está disponível em [mole.fit](https://mole.fit/).

[![Baixar Clareira 0.5.4 para Mac com Apple Silicon (.dmg)](https://img.shields.io/badge/Baixar_Clareira_0.5.4-DMG-0A6552?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.4/Clareira-0.5.4-arm64.dmg)

**Apple Silicon (ARM64) · macOS 14 ou posterior** · [Notas da versão](https://github.com/Rodriguinaraujo/Clareira/releases/tag/v0.5.4) · [SHA-256](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.4/Clareira-0.5.4-arm64.dmg.sha256)

[Guia de uso](docs/GUIA.md) · [Como funciona](docs/PROJETO.md) · [Créditos e fontes](CREDITOS.md) · [Licença GPL-3.0](LICENSE)

| Visão geral | Monitor da barra de menus |
| :---: | :---: |
| [![Visão geral](docs/images/overview-pt.png)](docs/images/overview-pt.png) | [![Monitor da barra de menus](docs/images/monitor-pt.png)](docs/images/monitor-pt.png) |

## Primeiros passos

Abra o [instalador .dmg](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.4/Clareira-0.5.4-arm64.dmg), arraste **Clareira** para **Aplicativos**, ejete a imagem e abra a cópia instalada. Se estiver atualizando, selecione **Auto** para a ventoinha e encerre a versão anterior antes de substituí-la.

O instalador tem assinatura ad hoc e não foi notarizado pela Apple. O macOS pode bloquear a abertura.

### Atualizações pelo app (a partir da 0.5.3)

Quem usa a 0.5.2 precisa fazer a próxima atualização manualmente. A partir da 0.5.3, o Clareira consulta as versões estáveis no GitHub ao abrir e a cada 24 horas. Um ponto aparece ao lado de **Atualizações** quando há uma nova versão. Nessa tela, você pode desativar a busca automática ou clicar em **Verificar agora**. Escolha **Atualizar Clareira…** para revisar e instalar uma versão assinada com o [Sparkle](https://sparkle-project.org/). Coloque a ventoinha em **Auto** antes de reiniciar.

### Idioma

A partir da versão 0.5.2, use o seletor com o ícone de globo na barra lateral. **Automático** usa português quando o idioma principal do Mac é uma variante do português e inglês em todos os outros casos. Selecione **Português** ou **Inglês** para manter sua preferência entre sessões.

### O que acontece na primeira abertura?

1. O Clareira procura o Mole no Mac e verifica a versão local.
2. Se encontrar o Homebrew e faltar o Mole, o app oferece **Instalar Mole**. A instalação só começa quando você confirmar o comando `brew install mole`.
3. Se faltar o Homebrew, clique em **Obter Homebrew** e siga as instruções do [site oficial](https://brew.sh/pt-br/). Volte ao Clareira para continuar.
4. Se preferir, escolha **Localizar Mole…** ou **Agora não**. Você pode retomar em **Atualizações**.

## O que você pode fazer

| Área | Função |
| --- | --- |
| Visão geral | Acompanhar o uso de CPU, memória e armazenamento. |
| Barra de menus | Clicar no ícone de folha ou usar ⌘⇧M com o app ativo para ver gráficos, bateria, rede e processos. |
| Análise de disco | Navegar pelas pastas, encontrar arquivos grandes e conferir a localização no Finder. |
| Limpeza | Revisar categorias e arquivos antes de enviar os itens selecionados à Lixeira. |
| Desinstalador | Revisar o aplicativo e seus dados associados separadamente. |
| Otimização | Simular tarefas, revisar os efeitos e confirmar apenas as desejadas. |
| Instaladores | Filtrar pacotes por idade e revisar tamanho e localização. |
| Histórico | Consultar datas, caminhos, tamanho enviado à Lixeira e espaço liberado. |
| Atualizações | Atualizar o Mole, consultar novas versões do Clareira e abrir um DMG local. |

**Antes de limpar**, confira os caminhos selecionados. O espaço dos itens enviados à Lixeira só é liberado ao esvaziá-la. Algumas tarefas de otimização fazem exclusões permanentes e mostram um aviso próprio.

O controle manual da ventoinha é opcional e limitado ao MacBook Pro M1 de uma ventoinha (`MacBookPro17,1`). Consulte o [guia de operação e remoção do serviço](docs/GUIA.md#ventoinha) antes de autorizar o auxiliar de sistema.

### Controle da ventoinha na 0.5.4

Se você já usava o controle manual, escolha **Janela → Instalar ou reparar controle da ventoinha…** e autorize a migração uma vez. Nas próximas versões oficiais com o mesmo auxiliar, o primeiro comando da ventoinha baixa e valida automaticamente `ClareiraFan.sig` do GitHub. O Clareira guarda a assinatura para uso offline. Se a validação falhar, conecte-se à internet e tente novamente. Trocar o auxiliar ou reinstalar o serviço requer autorização.

## Desenvolvimento

Para compilar o app a partir do código-fonte, instale as ferramentas de linha de comando do Xcode com Swift 6 ou posterior e execute na raiz do projeto.

```sh
./Scripts/build-app.sh
open dist/Clareira.app
```

Para testar a primeira abertura, verificar as traduções e gerar o instalador, use os comandos a seguir.

```sh
./Scripts/test.sh
./Scripts/build-dmg.sh
```

Os testes simulam a disponibilidade das dependências e verificam a escolha do idioma e os textos com valores dinâmicos. O segundo comando gera uma cópia versionada do app, o instalador e um arquivo de verificação SHA-256 em `dist/`. Para entender a estrutura, os dados locais e os limites da integração, consulte a [documentação técnica](docs/PROJETO.md).

## Créditos

O Clareira usa o [Mole de tw93 e colaboradores](https://github.com/tw93/Mole), instalado separadamente. A integração foi validada com o Mole 1.77.0. Agradecemos à comunidade do Mole por disponibilizar o CLI sob a [GPL-3.0](https://github.com/tw93/Mole/blob/main/LICENSE). Veja as [referências e atribuições](CREDITOS.md).
