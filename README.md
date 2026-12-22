# Clareira

**Manutenção e monitoramento do macOS em português**, com uma interface nativa em SwiftUI para o [Mole CLI](https://github.com/tw93/Mole). O Clareira é um projeto independente. O aplicativo gráfico oficial do Mole está disponível em [mole.fit](https://mole.fit/).

[![Baixar Clareira 0.5.1 para Mac com Apple Silicon (.dmg)](https://img.shields.io/badge/Baixar_Clareira_0.5.1-DMG-0A6552?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.1/Clareira-0.5.1-arm64.dmg)

**Apple Silicon (ARM64) · macOS 14 ou posterior** · [Notas da versão](https://github.com/Rodriguinaraujo/Clareira/releases/tag/v0.5.1) · [SHA-256](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.1/Clareira-0.5.1-arm64.dmg.sha256)

[Guia de uso](docs/GUIA.md) · [Como funciona](docs/PROJETO.md) · [Créditos e fontes](CREDITOS.md) · [Licença GPL-3.0](LICENSE)

## Primeiros passos

Abra o [instalador .dmg](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.1/Clareira-0.5.1-arm64.dmg), arraste **Clareira** para **Aplicativos**, ejete a imagem e abra a cópia instalada. Se estiver atualizando, selecione **Auto** para a ventoinha e encerre a versão anterior antes de substituí-la.

O instalador tem assinatura ad hoc e não foi notarizado pela Apple. O macOS pode bloquear a abertura.

### O que acontece na primeira abertura?

1. O Clareira procura o Mole no Mac e verifica a versão local.
2. Se encontrar o Homebrew e faltar o Mole, o app oferece **Instalar Mole**. A instalação só começa quando você confirmar o comando `brew install mole`.
3. Se faltar o Homebrew, clique em **Obter Homebrew** e siga as instruções do [site oficial](https://brew.sh/pt-br/). Volte ao Clareira para continuar.
4. Se preferir, escolha **Localizar Mole…** ou **Agora não**. Você pode retomar em **Atualizações**.

## O que você pode fazer

| Área | Função |
| --- | --- |
| Visão geral | Acompanhar o uso de CPU, memória e armazenamento. |
| Barra de menus | Abrir a folha ou usar ⌘⇧M com o app ativo para ver gráficos, bateria, rede e processos. |
| Análise de disco | Navegar pelas pastas, encontrar arquivos grandes e conferir a localização no Finder. |
| Limpeza | Revisar categorias e arquivos antes de enviar os itens selecionados à Lixeira. |
| Desinstalador | Revisar o aplicativo e seus dados associados separadamente. |
| Otimização | Simular tarefas, revisar os efeitos e confirmar apenas as desejadas. |
| Instaladores | Filtrar pacotes por idade e revisar tamanho e localização. |
| Histórico | Consultar datas, caminhos, tamanho enviado à Lixeira e espaço liberado. |
| Atualizações | Verificar a instalação, atualizar o Mole e abrir um novo pacote local do Clareira. |

**Antes de limpar**, confira os caminhos selecionados. O espaço dos itens enviados à Lixeira só é liberado ao esvaziá-la. Algumas tarefas de otimização fazem exclusões permanentes e mostram um aviso próprio.

O controle manual da ventoinha é opcional e limitado ao MacBook Pro M1 de uma ventoinha (`MacBookPro17,1`). Consulte o [guia de operação e remoção do serviço](docs/GUIA.md#ventoinha) antes de autorizar o auxiliar de sistema.

## Desenvolvimento

Para compilar o app a partir do código-fonte, instale as ferramentas de linha de comando do Xcode com Swift 6 ou posterior e execute na raiz do projeto.

```sh
./Scripts/build-app.sh
open dist/Clareira.app
```

Para testar a primeira abertura e gerar o instalador, use os comandos a seguir.

```sh
./Scripts/test.sh
./Scripts/build-dmg.sh
```

Os testes de primeira abertura simulam a disponibilidade das dependências. O segundo comando gera uma cópia versionada do app, o instalador e um arquivo de verificação SHA-256 em `dist/`. Para entender a estrutura, os dados locais e os limites da integração, consulte a [documentação técnica](docs/PROJETO.md).

## Créditos

O Clareira usa o [Mole de tw93 e colaboradores](https://github.com/tw93/Mole), instalado separadamente. A integração foi validada com o Mole 1.77.0. Agradecemos à comunidade do Mole por disponibilizar o CLI sob a [GPL-3.0](https://github.com/tw93/Mole/blob/main/LICENSE). Veja as [referências e atribuições](CREDITOS.md).
