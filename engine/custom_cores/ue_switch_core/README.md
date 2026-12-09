# Nintendo Switch experimental (Windows x64)

O núcleo carrega o runtime .NET privado no processo do Universal Emu. Não inicia o executável do Ryujinx.
O adaptador precisa de OpenGL 4.5, mantém o perfil e a NAND em `<system_directory>/switch` e lê as chaves do usuário em `switch/system` dentro desse diretório. A NAND inclui os saves internos, separados dos save states do frontend. Não há importação automática de firmware ou de perfis do launcher.

## Compilação

Use PowerShell no ambiente x64 do Visual Studio 2022 com o SDK .NET 10.0.301 ou posterior da mesma versão principal. Use um checkout dedicado, pois o script aplica o patch ao código-fonte.

```powershell
git clone https://git.ryujinx.app/projects/Ryubing/ Ryubing
git -C Ryubing checkout 12f681afd6898ba853373d895f7528af36686c7c
./build.ps1 -Ryujinx ./Ryubing -DotnetRoot $env:DOTNET_ROOT -Out ./out
```

Copie apenas `ue_switch_libretro.dll` e a pasta `ue_switch` para a pasta `cores` do aplicativo. O patch direciona o vídeo para o FBO do host, captura PCM estéreo e aguarda a thread de preempção antes de destruir o sistema.

## Teste

Compile `cl /EHsc bridge_smoke.cpp`. Execute a partir da pasta que contém a bridge.dll confiável, com os caminhos absolutos de cores, de um NRO próprio e de uma pasta de teste vazia. O teste inicializa duas sessões, envia o botão A e encerra cada uma. Confira também o log em busca de exceções. Use uma pasta de teste sem dados pessoais.

O teste de ciclo de vida não verifica pixels, som audível nem a resposta do jogo. O núcleo aceita botões digitais, sem analógicos, teclado virtual, vibração ou save states. Os diálogos interativos estão desativados. O launcher permanece disponível para os jogos já cadastrados.
