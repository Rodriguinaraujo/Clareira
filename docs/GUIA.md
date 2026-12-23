# Guia do Clareira

App nativo para macOS 14 ou posterior que usa o executável `mo` do Homebrew. A interface está disponível em português e inglês. A visão geral exibe gráficos de CPU, memória e disco e se atualiza a cada 15 segundos enquanto está ativa.

## Escolher o idioma

Na parte inferior da barra lateral, clique no seletor ao lado do globo. A opção inicial **Automático** usa o primeiro idioma da lista do Mac. Português do Brasil, de Portugal e outras variantes ativam o português. Os demais idiomas ativam o inglês, mesmo quando o português aparece como segunda opção.

Escolha **Português** ou **Inglês** para substituir a seleção automática. A escolha fica salva no Mac. Se a interface estiver em inglês, selecione **Language → Automatic** para voltar à detecção automática. Os diálogos fornecidos pelo macOS seguem as preferências do sistema.

## Ferramentas

- **Análise de disco** mostra os cinco maiores itens da pasta e agrupa o restante no gráfico. Clique nas pastas para entrar e use as setas para voltar, avançar ou subir um nível. Clique em um arquivo para localizá-lo no Finder.
- **Maiores arquivos** busca até 30 arquivos por tamanho em toda a pasta, incluindo subpastas. A busca ignora links simbólicos e o interior de pacotes. Resultados parciais aparecem sinalizados.
- **Lixeira no analisador** permite mover um arquivo ou uma pasta com todo o conteúdo após confirmação. O Clareira verifica a identidade do item antes de movê-lo e atualiza a análise em seguida.
- **Limpeza** gera uma prévia com `mo clean --dry-run` e organiza a lista detalhada do Mole por categoria. Expanda uma categoria para selecionar arquivos e pastas individualmente. A estimativa usa os tamanhos arredondados do Mole e inclui cada pasta com todo o conteúdo uma única vez.
- **Mover para a Lixeira** pede confirmação e verifica novamente a identidade, a data de modificação e o tamanho de cada entrada selecionada. A verificação de pastas considera a própria pasta. A prévia expira em dez minutos. O espaço é liberado quando você esvazia a Lixeira.

A seleção da tela de limpeza aceita itens em `~/Library/Caches`, `~/Library/Logs`, `~/.npm/_logs`, `~/.cache/pip` e no cache de atualização do Google. Caminhos simbólicos, itens sem medição e locais fora dessas pastas são ignorados. O formato da prévia foi validado com o Mole 1.77.0.

## Monitor na barra de menus

Clique na folha na barra de menus ou use **⌘⇧M** com o Clareira ativo. O painel usa o coletor `bin/status-go` do Mole a cada dois segundos e mantém até um minuto de amostras enquanto está aberto. Clique em **Memória** ou **CPU** para ordenar os processos informados pelo Mole. O botão **Abrir Clareira** traz a janela principal de volta. Use **⌘Q** para encerrar o app.

A GPU pode usar uma leitura do IOKit. A temperatura da CPU mostra o maior valor dos sensores de núcleo disponíveis via HID, com o Mole como alternativa. O giro é a razão entre a rotação atual e o limite máximo informado pelo SMC. Zero RPM significa que a ventoinha está parada. Os indicadores de câmera e microfone consultam o estado dos dispositivos padrão sem gravar áudio ou vídeo.

### Ventoinha

O controle manual está habilitado apenas no MacBook Pro M1 de uma ventoinha (`MacBookPro17,1`) com leituras válidas e o auxiliar empacotado. Usa interfaces privadas que podem mudar com o macOS. **Auto** devolve o controle ao sistema. **Resfriar** solicita 70% da rotação máxima e **Máx** solicita 100%. A seleção destacada reflete a leitura do controlador.

No primeiro uso, autorize a instalação pelo macOS ou escolha **Janela → Instalar ou reparar controle da ventoinha…**. Depois, alterne diretamente entre os três modos. Ao reduzir de Máx para Resfriar, o serviço devolve o controle ao macOS e aguarda a rotação cair. Se for necessário manter a rotação alta, a ventoinha fica em Auto.

O prazo de cinco minutos começa com o primeiro modo manual e não reinicia ao alternar entre Resfriar e Máx. A sessão continua ao fechar o painel. O auxiliar tenta restaurar Auto no fim do prazo, ao encerrar o Clareira, ao perder a conexão, se a CPU superar 80 °C, se houver pressão térmica, se a rotação não responder ou se as leituras necessárias falharem. Uma interrupção forçada do auxiliar pode impedir a restauração. Confira o modo no painel e use Auto se necessário.

O serviço do sistema `local.clareira.mac.fan` é ativado sob demanda pelo launchd. A instalação grava o binário em `/Library/PrivilegedHelperTools/local.clareira.mac.fan` e o registro em `/Library/LaunchDaemons/local.clareira.mac.fan.plist`. O canal XPC verifica as assinaturas dos dois executáveis e a conta que instalou o serviço. Ao migrar da 0.5.3 ou anterior, selecione **Auto** e depois **Janela → Instalar ou reparar controle da ventoinha…**. Autorize a troca do auxiliar uma vez. A cópia que recebeu essa autorização funciona offline.

Em cada atualização oficial compatível a partir da 0.5.4, o primeiro comando da ventoinha consulta o arquivo público `ClareiraFan.sig` da versão no GitHub. O app verifica e guarda a assinatura localmente. Sem rede e sem uma assinatura válida em cache, o app recusa o comando. Reconecte-se e tente de novo. A consulta ocorre ao usar a ventoinha, mesmo se a verificação automática de novas versões estiver desativada. Nenhuma leitura dos sensores é enviada.

O Clareira não armazena senha. Outra conta, um auxiliar diferente ou a reinstalação do serviço exigem autorização administrativa. Uma compilação própria não recebe autorização da assinatura de outra cópia.

Para desinstalar, selecione **Auto** e depois **Janela → Remover controle da ventoinha…** antes de apagar o app. A remoção também exige autorização de administrador.

## Desinstalador

A lista vem de `mo uninstall --list`. Você também pode escolher um aplicativo local pelo Finder. Na revisão, marque o pacote do aplicativo e cada arquivo ou pasta que deseja enviar à Lixeira. Todos começam desmarcados. Encerre o aplicativo antes de confirmar.

O Clareira procura correspondências exatas com o identificador do aplicativo na Biblioteca do usuário. Isso inclui caches, registros, preferências, dados de navegação, estado salvo, scripts, suporte e contêineres. Podem existir outros resíduos com nomes diferentes ou em pastas do sistema. Quando detecta outra cópia com o mesmo identificador, o Clareira oferece apenas o pacote. Aplicativos da Apple e o próprio Clareira ficam protegidos.

A remoção usa a Lixeira do macOS. Para aplicativos instalados pelo Homebrew, o registro do pacote continua no Homebrew.

## Otimização

Marque as tarefas desejadas e use **Simular** para consultar o resultado previsto de cada uma. **Revisar e executar** abre a lista de ações para confirmação. As tarefas que excluem dados diretamente têm aviso de exclusão permanente. A simulação reflete o estado do Mac no momento da consulta.

O Clareira chama uma tarefa por vez usando as funções da instalação local do Mole 1.77.0 e respeita as proteções do arquivo `whitelist_optimize`. A integração depende das bibliotecas internas do Mole. A tela inclui 13 tarefas sem elevação de privilégios. A verificação de volume e as tarefas que exigem administração ficam fora da lista. A auditoria de início de sessão pode pedir acesso aos Eventos do Sistema.

## Instaladores

Clique em **Buscar** para examinar os locais padrão do Mole ou em **Escolher pasta** para pesquisar uma pasta específica e suas subpastas até 64 níveis. A lista usa a data de modificação, do mais antigo ao mais recente. O filtro inicial mostra arquivos com 30 dias ou mais. Trocar o período limpa a seleção.

O Clareira usa a busca do Mole 1.77.0 para localizar arquivos DMG, PKG, MPKG, ISO e XIP. O Mole também inspeciona os primeiros 50 nomes em arquivos ZIP e busca indícios de aplicativos ou instaladores. Imagens de disco podem conter outros dados. A lupa mostra o item no Finder.

Em **Revisar seleção**, confira nome, pasta, tamanho e data dos itens marcados. A confirmação envia os arquivos selecionados à Lixeira após verificar a identidade, o tamanho e a última modificação de cada um. Itens que falharem aparecem no resumo.

## Histórico

Abra **Histórico** e escolha uma limpeza para consultar a data, o horário e os caminhos originais. A busca aceita parte do nome ou do caminho. Uma pasta movida aparece como uma entrada com o tamanho contabilizado na revisão.

O Clareira registra os envios bem-sucedidos à Lixeira de Limpeza, Instaladores, Desinstalador e Análise de disco, a partir da versão 0.4.3. Os arquivos de histórico ficam em `~/Library/Application Support/Clareira/History`. A tela também lê o arquivo local `~/Library/Logs/mole/operations.log`. Os registros antigos em formato tabular sem identificação de sessão são agrupados por dia local. Simulações e tentativas sem remoções ficam fora dos totais.

O espaço liberado é uma estimativa baseada nas exclusões diretas registradas pelo Mole. O envio à Lixeira libera 0 B naquele momento. O tamanho enviado fica registrado mesmo se você restaurar os itens ou esvaziar a Lixeira posteriormente.

## Instalar e atualizar

Para instalar a versão 0.5.2 em um Mac com Apple Silicon, abra `dist/Clareira-0.5.2-arm64.dmg` e arraste o Clareira para o atalho **Aplicativos**. Ejete o disco e abra a cópia instalada. A imagem inclui instruções e o auxiliar opcional da ventoinha. O Mole é instalado separadamente.

Se o Mole estiver ausente, a janela inicial oferece **Instalar Mole**, **Localizar Mole…** e **Agora não**. Escolher instalar autoriza o comando exibido. O resultado aparece em **Atualizações**. Se também faltar o Homebrew, clique em **Obter Homebrew**, siga as instruções no site oficial e volte ao Clareira. Ao detectar o Homebrew, o app oferece a instalação do Mole. Se adiar, você pode retomar pela tela de atualizações ou reabrir o app.

Em **Atualizações**, a verificação local mostra a versão detectada ao iniciar o Clareira. **Verificar agora** repete o diagnóstico sem atualizar o computador. O app procura `mo` e `mole` nas pastas padrão do Homebrew, em `~/homebrew/bin` e no PATH. Use **Localizar Mole…** para escolher uma instalação completa em outra pasta. A escolha é salva para as próximas sessões.

**Instalar Mole…** e **Atualizar Mole…** solicitam confirmação antes de executar o Homebrew e podem baixar dependências. O app verifica a instalação novamente ao finalizar. Sem Homebrew, a tela oferece o link de instalação. A atualização pelo Homebrew só fica disponível para o Mole localizado no Cellar correspondente.

A partir da versão 0.5.3, o Clareira consulta a última Release estável do GitHub na abertura e a cada 24 horas enquanto está em execução. Desative a opção em **Atualizações** se preferir usar apenas **Verificar agora**. Quando aparecer o indicador na barra lateral, salve seu trabalho, aguarde o fim das operações, selecione Auto na ventoinha e clique em **Atualizar Clareira…**. Confirme a atualização e a reinicialização na janela do Sparkle. Se o pacote falhar na verificação, interrompa a instalação e confira a Release oficial.

Para atualizar manualmente a partir da versão 0.5.2 ou usar um pacote local, use **Abrir atualização .dmg…** e selecione o novo pacote local. Coloque a ventoinha em Auto, encerre o app e substitua a cópia em Aplicativos. O histórico de limpezas fica na Biblioteca do usuário. Consulte as condições de autorização na seção [Ventoinha](#ventoinha).
