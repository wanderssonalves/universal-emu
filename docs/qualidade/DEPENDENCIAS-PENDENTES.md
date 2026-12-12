# Dependências e conteúdo pendentes

| Sistema | Resultado | Arquivo ou ação necessária |
| --- | --- | --- |
| PlayStation 2 | A ISO de Black tem descritores PlayStation/ISO9660 e UDF. A pasta `bios/pcsx2/bios` do perfil está vazia. | Colocar um dump de BIOS do próprio PS2, de 4 MiB, por exemplo `SCPH-70012.bin`, em `%LOCALAPPDATA%\UniversalEmu\bios\pcsx2\bios`. O nome pode variar conforme o modelo. |
| Dreamcast | `7z t` retornou código 2 e `Data Error` na faixa 3 e no descritor de Sonic Adventure 2. | Fornecer uma nova cópia do conjunto `.gdi` com todas as faixas e seus nomes originais, ou uma imagem `.chd` válida. |
| Saturn | Sonic R tem assinatura HTML. O 7-Zip rejeita o arquivo com código 2. | Fornecer uma imagem própria em `.cue` com todas as faixas ou em `.chd`. A execução também depende de BIOS compatível com a região conforme o catálogo. |
| GameCube | A causa do frame preto foi a pasta `Sys` incompleta. Com os arquivos oficiais Libretro, a ISO NKit original produziu vídeo no core instalado. | Validar corrida e controles na interface. Em outra instalação, use os arquivos `dolphin-emu/Sys` do pacote oficial Dolphin da Libretro no diretório de BIOS. |
| PlayStation 3 | O PUP local foi aceito pelo RPCS3. O boot headless confirmou firmware 4.93, detectou a ISO, o serial BLUS31584 e carregou `PS3_GAME/USRDIR/EBOOT.BIN`. | Validação gráfica na interface e teste de saves pendentes. |
| Wii U | `7z t` aprovou o RAR e o Cemu independente abriu o `title.tmd` local com Vulkan. | A validação de gameplay, controle e saves continua pendente. |
| PlayStation Vita | O executável ARM64 foi preservado em backup. A instalação Desktop agora usa Vita3K x64. A CLI instalou o firmware local 3.74 e gerou `vs0` e `os0`. | Teste completo de execução com título compatível na interface. |
