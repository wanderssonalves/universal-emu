# Dependências e conteúdo pendentes

## Após os novos downloads de 13/12/2026

- PS2 recebeu uma BIOS válida 0200AC20040614. O arquivo extraído funcionou em ambiente de teste. Na instalação, o destino é %LOCALAPPDATA%\UniversalEmu\bios\pcsx2\bios\ps2-0200a-20040614-100909.bin.
- Dreamcast recebeu uma cópia USA válida de Sonic Adventure 2 com CUE e três faixas. Não é preciso substituir a imagem para continuar os testes.
- Saturn Bomberman USA tem 30 faixas válidas. A BIOS americana fornecida foi validada no Beetle Saturn. A cópia de teste fica isolada. O destino na instalação é %LOCALAPPDATA%\UniversalEmu\bios\mpr-17933.bin. Sonic R continua inválido.

## Histórico anterior aos novos downloads

| Sistema | Resultado | Arquivo ou ação necessária |
| --- | --- | --- |
| PlayStation 2 | A ISO de Black tem descritores PlayStation/ISO9660 e UDF. A pasta `bios/pcsx2/bios` do perfil está vazia. | Colocar um dump de BIOS do próprio PS2, de 4 MiB, por exemplo `SCPH-70012.bin`, em `%LOCALAPPDATA%\UniversalEmu\bios\pcsx2\bios`. O nome pode variar conforme o modelo. |
| Dreamcast | `7z t` retornou código 2 e `Data Error` na faixa 3 e no descritor de Sonic Adventure 2. | Fornecer uma nova cópia do conjunto `.gdi` com todas as faixas e seus nomes originais, ou uma imagem `.chd` válida. |
| Saturn | Sonic R tem assinatura HTML. O 7-Zip rejeita o arquivo com código 2. | Fornecer uma imagem própria em `.cue` com todas as faixas ou em `.chd`. A execução também depende de BIOS compatível com a região conforme o catálogo. |
| GameCube | A causa do frame preto foi a pasta `Sys` incompleta. Com os arquivos oficiais Libretro, a ISO NKit original produziu vídeo no core instalado. | Validar corrida e controles na interface. Em outra instalação, use os arquivos `dolphin-emu/Sys` do pacote oficial Dolphin da Libretro no diretório de BIOS. |
| PlayStation 3 | O PUP local foi aceito pelo RPCS3. O boot headless confirmou firmware 4.93, detectou a ISO, o serial BLUS31584 e carregou `PS3_GAME/USRDIR/EBOOT.BIN`. | Validação gráfica na interface e teste de saves pendentes. |
| Wii U | `7z t` aprovou o RAR e o Cemu independente abriu o `title.tmd` local com Vulkan. | A validação de gameplay, controle e saves continua pendente. |
| PlayStation Vita | O executável ARM64 foi preservado em backup. A instalação Desktop agora usa Vita3K x64. A CLI instalou o firmware local 3.74 e gerou `vs0` e `os0`. | Teste completo de execução com título compatível na interface. |

## Histórico anterior aos novos downloads

- **PS2** — A pasta de BIOS continua vazia. A busca por imagens de 4 MiB nos diretórios de emulação, downloads e testes anteriores não encontrou um dump de PS2.
- **Dreamcast** — O novo teste com `7z t` reproduziu os dois erros de dados (código 2). O índice do 7-Zip declara 1.185.760.800 bytes para a faixa 3. A cópia extraída tem 247.974.328 bytes e falta o descritor GDI de 234 bytes. As faixas 1 e 2 têm os tamanhos declarados. Não foi localizada outra cópia de Sonic Adventure 2.
- **Saturn** — O único arquivo de Sonic R localizado tem 8.484 bytes e começa com `<!DOCTYPE HTML>`.
- **PS3** — O arquivo ainda se chama `PS3UPDAT.adding`. A assinatura é `SCEUF` e o tamanho de 206.197.916 bytes corresponde à soma dos tamanhos de cabeçalho e dados declarados. Isso não verifica a integridade criptográfica. O arquivo `dev_flash/vsh/etc/version.txt` indica 4.93 tanto no perfil quanto no RPCS3 do Desktop.
- **Vita** — As pastas `os0` e `vs0` estão presentes no perfil. O teste de integridade com `7z t` passou nos 12 arquivos de `vitaforge.vpk`. O pacote está disponível para testar a execução do homebrew.
- **Switch** — Os caminhos cadastrados de Let's Go Pikachu e Brilliant Diamond (NSP), Sword e Scarlet (XCI) existem. O nome do arquivo de Sword menciona atualização e DLCs, mas a ativação desses conteúdos exige validação no motor. O pacote `Shield Beta Eng.rar` contém modificações para RomFS sem imagem de jogo identificada.
