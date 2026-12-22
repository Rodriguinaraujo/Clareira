# Créditos e origem do código

## Clareira

Projeto independente mantido por [Rodriguinaraujo](https://github.com/Rodriguinaraujo). O Clareira fornece a interface em português, a integração em Swift com o macOS, as telas de revisão, o histórico local e o serviço opcional de controle da ventoinha. O código é distribuído sob a [GNU GPL versão 3](LICENSE).

## Mole

Agradecemos a [tw93](https://github.com/tw93) e aos [colaboradores do Mole](https://github.com/tw93/Mole/graphs/contributors) pelo desenvolvimento e manutenção das ferramentas de linha de comando que viabilizam esta integração.

- [Código-fonte e documentação do Mole](https://github.com/tw93/Mole)
- [Licença GNU GPL v3 do Mole](https://github.com/tw93/Mole/blob/main/LICENSE)
- [Diretrizes de marca do projeto original](https://github.com/tw93/Mole/blob/main/TRADEMARK.md)

O Clareira usa o executável local `mo`, o coletor de status e funções dos scripts de instaladores e otimização da instalação do Mole. A integração foi testada com a versão 1.77.0. A instalação do Mole é separada e usa o [Homebrew](https://brew.sh/pt-br/). O instalador do Clareira não inclui o executável nem os scripts do Mole.

Mole e seu logotipo pertencem ao projeto original. O Clareira tem nome e identidade próprios, sem vínculo oficial ou endosso do projeto Mole. Para conhecer o produto gráfico oficial, visite [mole.fit](https://mole.fit/).

## Referências técnicas

O monitor e o controle térmico usam interfaces do macOS. Os projetos [apple_sensors](https://github.com/fermion-star/apple_sensors) e [fanctl](https://github.com/tungmv/fanctl) serviram como referências técnicas para as leituras HID e a comunicação com o SMC. Esses aplicativos não são instalados pelo Clareira.

## Sparkle

O Clareira usa o [Sparkle](https://github.com/sparkle-project/Sparkle) para verificar e instalar atualizações assinadas. A [licença e os avisos dos autores](https://github.com/sparkle-project/Sparkle/blob/2.11.0/LICENSE) acompanham o aplicativo em `Contents/Resources/Sparkle-LICENSE`.
