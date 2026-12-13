# Correções e integração no Windows

## Retomada de 13/12/2026

- O importador lê o tamanho de volume ISO 9660 em ambas as ordens de bytes e rejeita volumes truncados ou com descritores inconsistentes. Cinco ISOs reais mantiveram a identificação. Uma cópia reduzida a 64 KiB foi rejeitada. Esse teste não substitui a validação de todo o conteúdo.
- A bridge agora aceita o comando experimental de sensores definido no cabeçalho libretro e o valor legado 25. A seleção do Nunchuk usa a assinatura Wii e o prefixo RMG do disco. A tabela de controles da DLL local associa WiiMote + Nunchuk ao ID 769. O teste unitário cobre o movimento simulado. O ponteiro e a movimentação em jogo continuam pendentes.
- Rust passou em check, 30 testes ativos e build release. Clippy concluiu com avisos. Dois testes adicionais passaram individualmente, carga das DLLs e framebuffer OpenGL. O Flutter usou uma cópia local do SDK, cache offline e o snapshot da ferramenta via Dart. Os 19 testes e a compilação Windows passaram. A análise reportou 46 informações e um aviso sobre showLabel.
- SHA-256 da bridge release e da cópia no build Flutter corresponde a B292C6A7632F8C6D0DF8223C7481EA0421C974A0A436A2042D652389F893208A. A instalação anterior permaneceu intacta. A área de trabalho e o índice Git principal estão fora do escopo de escrita disponível. O acesso de automação ao aplicativo foi recusado. GitHub e Actions ficaram inacessíveis pela rede.
- Os commits f5f38c3 e 968310c estão no histórico local. O patch de 9db914c equivale a 810b86b. O repositório de integração separado contém os commits desta retomada.

## Correções verificadas em 12/12/2026

| Área | Falha ou lacuna | Correção e evidência |
| --- | --- | --- |
| Dolphin Wii | O encerramento bloqueava depois de `retro_deinit` e da limpeza do contexto. | A bridge mantém uma referência por DLL Dolphin no Windows para evitar o descarregamento entre sessões. Foram 10 encerramentos no mesmo processo, de 182 a 476 ms, seguidos da abertura de outro core. |
| Dolphin GameCube | A pasta `Sys` parcial deixava Need for Speed em um frame preto. Os logs indicaram especificamente falta da fonte GameCube. | Os dados oficiais Libretro foram adicionados ao diretório de BIOS preservando os existentes. A mesma DLL e a mesma ISO NKit entregaram 305 frames visíveis; DolphinTool também verificou a ISO integral. |
| LRPS2 | A interface mostrava código genérico ao faltar BIOS. | A ABI existente foi preservada e ganhou uma função que retorna diagnóstico textual por chamada. Black reproduziu a mensagem com a pasta de BIOS e o nome de exemplo. A inicialização do jogo continua dependente de uma BIOS válida. |
| Importação | O fluxo aceitava extensões sem verificar a assinatura e podia substituir metadados ao reimportar. | Inspeção de assinatura, validação de ISO e referências CUE/GDI, extração em staging, verificação de CRC pelo extrator e comparação de conteúdo para duplicatas. A barra mostra o item em extração e permite cancelar. Pacote RAR real de Wii U e amostra 7z válida foram extraídos. Os dois arquivos corrompidos foram rejeitados. |
| Cemu Wii U | Pacotes com `title.tmd` ficavam fora da importação. | O catálogo e o importador reconhecem o TMD acompanhado pelo ticket e pelos conteúdos exigidos. Cemu 2.6 abriu o pacote local Super Mario 3D World com Vulkan. O libretro emitiu apenas frames pretos nesse teste, portanto a instalação usa o executável Cemu para esse jogo. |
| RPCS3 | A pasta `dev_flash` estava vazia e o runtime relatava firmware ausente. | O firmware local 4.93 foi aceito pelo instalador RPCS3 e o executável x64 carregou o EBOOT de GTA: San Andreas em modo headless. |
| Vita3K | O executável do Desktop era ARM64 e a chamada passava caminho de arquivo em `-r`, opção reservada ao ID instalado. | A instalação x64 executou o instalador de firmware local 3.74 e importou o VPK de teste ao receber o caminho como argumento posicional. A execução interativa do homebrew segue pendente. |
| Nintendo 64 e PSP | A bridge antiga da instalação não continha os parâmetros de renderização. | A atualização do Desktop incorporou `f5f38c3`. Probes com a bridge revisada confirmaram vídeo, pausa, retomada, reset, save/load em diretório isolado e parada em ambos. PPSSPP OpenGL acelerado não entregou frames no teste, e Angrylion continua o padrão do N64. |
| Capas da Home | As duas linhas locais divergiam no enquadramento e na visibilidade dos títulos. | A atualização integrou as alterações de `9db914c` com o recorte mais recente. O Desktop exibiu as fileiras e as capas no perfil atual. |

O Flutter obteve as dependências, passou os 19 testes e compilou a versão Windows release. A análise estática não reportou erros, mas manteve avisos e informações. `cargo check`, `cargo test` e o Clippy foram executados. Os 28 testes Rust passaram e o Clippy reportou avisos. Nenhum motor customizado teve código alterado nesta rodada.

Foram auditadas 27 DLLs instaladas. A tabela registra nove áreas com correção ou mitigação comprovada. Seis sintomas continuam em aberto: boot do PS2 sem BIOS, arquivo Dreamcast corrompido, arquivo Saturn inválido, aceleração N64, aceleração PSP e renderização pelo Cemu libretro.

Um título foi acrescentado à biblioteca, Super Mario 3D World, levando-a de 22 a 23 entradas. O cadastro foi atualizado atomicamente e todas as entradas anteriores foram comparadas campo a campo. Foram restaurados o Quick Resume anterior de Pac-Man, o XP e o tempo de jogo atribuídos pela rodada de teste. A verificação dos 32 saves preexistentes no perfil encontrou os mesmos hashes do backup. O perfil e a instalação receberam backups separados.

O atalho habitual abriu a build atualizada com janela responsiva. O SHA-256 da bridge carregada em memória, da bridge copiada para o build local do Flutter e da bridge compilada em Rust é `165AED3D55DE25B81A7ED556C227CE4F1FCB747568A109EE96E3E48C503117D5`. O teste de interface anterior confirmou a mensagem de BIOS em Black e o retorno à biblioteca, e abriu Pac-Man pelo mesmo aplicativo. Na validação final, o serviço de automação do Windows ficou indisponível, e o processo e a DLL carregada foram verificados diretamente.

O processo de publicação para o GitHub começa com o push à `main` e produz o ZIP portátil de Windows x64. O resultado é disponibilizado no [workflow do Windows](https://github.com/wanderssonalves/universal-emu/actions/workflows/windows-release.yml).

## Segunda rodada de 13/12/2026

O LRPS2 descobria a BIOS, mas o host não devolvia pcsx2_bios. A bridge seleciona o primeiro nome válido em ordem alfabética no diagnóstico e preserva o texto durante a sessão. A mensagem de erro do Saturn informa as BIOS regionais se ambas estiverem ausentes. O importador identifica as assinaturas Sega na primeira faixa CUE e trata o aviso de dados excedentes do 7-Zip quando a extração termina com sucesso e sem erros em stderr. Os dois novos 7z tinham 38 bytes excedentes. A extração verificou os dados sem erros de CRC e o importador conferiu as referências das 33 faixas.

Passaram 31 testes ativos Rust e 19 Flutter. Check, Clippy e builds release concluídos. A análise Flutter manteve 47 apontamentos. SHA-256 da bridge final 0CE516BD481B315385F477338559F9C464E17607290511AAE0FF4151312527EB. A atualização local não contém BIOS ou jogos e não foi aplicada ao Desktop.
## Resolução do bloqueio do Saturn

O pacote fornecido passou no teste de integridade do 7-Zip. A BIOS USA de 524.288 bytes foi usada como mpr-17933.bin no diretório de sistema isolado. O Beetle Saturn passou de erro -2 para execução da fase 1-1 sem alterações adicionais no código. Nenhum arquivo de BIOS foi incluído no Git.