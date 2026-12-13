# Autoavaliação de motores no Windows x64

O executável `ue_self_eval` audita as DLLs da instalação Desktop e usa o mesmo `CoreSession` do aplicativo para executar os jogos sem a interface Flutter. Os resultados estão no [relatório Markdown](SELF-EVAL-REPORT.md) e no [JSON para automação](SELF-EVAL-REPORT.json).

## Rodar no PowerShell

Na raiz do projeto, execute o comando abaixo. Use a compilação release para comparar desempenho.

```powershell
cargo run --manifest-path engine/Cargo.toml --release -p ue_self_eval -- --seconds 10
```

Sem opções, o executor lê `library.json` de `%LOCALAPPDATA%\UniversalEmu`, consulta a subpasta `bios` e procura a instalação em `%USERPROFILE%\Desktop\Universal Emu`. A janela de 10 segundos começa após o primeiro framebuffer ou depois de 45 segundos de espera, o que ocorrer primeiro. Um frame preto também inicia a medição. A serialização e o encerramento ocorrem fora da janela de FPS.

| Opção | Efeito |
|---|---|
| `--seconds N` | Janela de 1 a 3600 segundos por jogo |
| `--repo DIR` | Raiz que contém o catálogo e a pasta do Flutter. Por padrão usa a árvore de compilação |
| `--desktop DIR` | Instalação com `cores` e `data/flutter_assets/assets` |
| `--profile DIR` | Perfil de leitura alternativo |
| `--bios DIR` | Substitui a base principal de firmware |
| `--fallback-bios DIR` | Usa outra base apenas se faltar firmware obrigatório e a segunda passar no diagnóstico. O JSON mantém o diagnóstico original |
| `--roms DIR` | Substitui a biblioteca por uma busca recursiva de arquivos extraídos |
| `--game ID=ARQUIVO` | Adiciona um jogo ao conjunto selecionado. Pode ser repetido |
| `--out DIR` | Destino dos dois relatórios. Padrão em `docs/qualidade` |
| `--strict` | Após gravar os resultados, retorna 1 se houver catálogo divergente ou motor ativo sem aprovação ou sem firmware obrigatório na base principal. Os motores históricos não bloqueiam o CI |

Os códigos de saída habituais são 0 para avaliação concluída e 2 para erro de execução. Em CI, arquive os dois relatórios por revisão antes da próxima rodada. A classificação por jogo aparece em `cores[].games[].status`. A lista de jogos usa a ordem dos caminhos locais, sem publicar nomes. Compare os índices somente com o mesmo conjunto de entradas.

### Seleção de jogos

Use subpastas com os IDs do catálogo para extensões ambíguas, por exemplo `pcsx2` e `ppsspp` para ISO. O scanner conta arquivos desconhecidos ou ambíguos em `ignored_files`. Arquivos BIN junto a CUE ou GDI não são iniciados separadamente. Use `--game` para indicar um arquivo específico. Um ZIP exige que o próprio motor aceite o pacote.

```powershell
engine\target\release\ue_self_eval.exe --roms D:\QA\jogos --bios D:\QA\bios --seconds 30 --out D:\QA\resultados --strict
```

O catálogo atual contém 23 motores. Handy, Beetle PCE Fast, Beetle WonderSwan e FinalBurn Neo permanecem na auditoria histórica das 27 DLLs e ficam fora da média enquanto não constarem no catálogo. Os nomes das DLLs de PS3, Vita e Wii U são resolvidos pelos aliases rpcs3, vita3k e cemu. A sincronização compara o conteúdo JSON completo, sem considerar espaços nem a ordem das propriedades dos objetos.

## Como interpretar a nota

| Critério | Pontos | Medição |
|---|---:|---|
| ABI | 1 | DLL PE32+ AMD64, carregamento, 25 símbolos Libretro e versão 1 |
| Boot | 1 | Sessão inicializada com a ROM |
| Vídeo | 2 | Pelo menos dois hashes RGB visíveis. Uma imagem estática vale 1. A amostragem ignora alfa e exige intensidade acima de 8 em algum canal |
| Desempenho | 1,5 | FPS médio de pelo menos 90% do alvo informado pelo motor, 1% low de pelo menos 50% e último frame nos 500 ms finais |
| Áudio | 1,5 | Taxa positiva, PCM estéreo com amplitude absoluta acima de 8 em algum canal e fila virtual vazia por no máximo 20% da janela |
| Entrada | 1 | Leitura de Start, A e direita na porta 0, frames posteriores e variação visual |
| Estado | 1 | Gravação e leitura com retorno de sucesso e arquivo não vazio. Motores sem serialização conservam o ponto |
| Encerramento | 1 | Retorno de unload e deinit, sem processo filho restante no Job Object |

**APROVADO** exige todos os critérios. **PARCIAL** indica imagem visível com algum critério incompleto. **DEPENDÊNCIA** vale 1 pela ABI quando falta jogo ou firmware obrigatório. **FALHA** vale 0 para erro de carga, crash, processo residual ou timeout. Tela preta e ausência de confirmação de deinit limitam a nota a 3.

A nota de cada motor é a média das entradas, inclusive ROMs cadastradas ausentes. Uma falha em qualquer jogo classifica o motor como falha. Se todas as entradas dependerem de arquivos ausentes, o motor fica em dependência. Resultados mistos sem falha ficam parciais. A nota geral dá o mesmo peso a cada motor ativo.

## Instrumentação e limites

- Cada DLL passa por uma sondagem em processo próprio. Cada jogo usa um novo processo. O pai libera a execução somente depois de associar o filho a um Job Object do Windows que encerra os descendentes quando é fechado. O limite de boot é 45 s. O supervisor permite até 48 s na espera do primeiro frame. A medição tem 5 s de tolerância, o teste de estado tem 23 s e as demais fases têm 10 s cada.
- Na versão 2 do JSON, `boot_ms` mede a inicialização da sessão e `first_frame_ms` mede o tempo desde o início do boot até o primeiro framebuffer. O segundo campo fica nulo se a espera expirar. Um jogo que emite frames inteiramente pretos é distinguido de um motor que nunca enviou pixels.
- O host conta frames com framebuffer atualizado, incluindo a leitura de volta da GPU quando disponível. O FPS usa a janela inteira. O tempo médio considera intervalos entre callbacks. O 1% low é 1000 dividido pela média em milissegundos do 1% de intervalos mais lentos, arredondando a quantidade para cima. Quadros duplicados sem pixels novos não contam.
- A fila de PCM simula 100 ms de capacidade e consumo na taxa declarada. Ela mede falta de amostras na origem, sem abrir a saída de áudio. A reprodução nos alto-falantes e a latência do dispositivo exigem validação separada.
- Os botões são pressionados em 20%, 40% e 60% da janela, cada um por 10% do tempo. O host ignora controles físicos nessa execução. A leitura da direita também conta quando o motor consulta o eixo X no qual o host reproduz o direcional. A animação de uma introdução também pode mudar a imagem. Uma tela inicial silenciosa ou parada pode exigir nova medição com uma janela maior.
- O JSON usa `state_ok: null` quando o motor não oferece estado ou a medição foi interrompida antes do teste. Os códigos de gravação e leitura seguem `StateOpStatus` do host. Uma queda no encerramento pode deixar métricas parciais com `deinitialized: false` e tempo de encerramento indisponível, indicado por zero.
- O contador de threads é informativo e não reduz a nota. O processo pai usa um Job Object do Windows para verificar se processos filhos continuam ativos após o encerramento. Threads de runtime ou driver podem permanecer no processo isolado até a sua saída.
- O diagnóstico chama `diagnose_core_firmware` e complementa Lynx, Saturn e Switch. Presença de arquivo não comprova compatibilidade regional, integridade criptográfica ou instalação completa. As versões independentes de emuladores externos podem se comportar de forma diferente da DLL Libretro.
- Use DLLs e jogos confiáveis. O isolamento protege a sessão contra falhas e separa os diretórios de gravação, sem criar uma fronteira de segurança para código nativo. O executor fornece o caminho original da ROM para preservar referências relativas de discos. Ele redireciona o perfil dos filhos e copia os insumos de firmware para diretórios temporários. Saves, estados e logs dos filhos não integram os relatórios. Mantenha jogos, firmware e chaves fora do Git.
