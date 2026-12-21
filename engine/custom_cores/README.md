# Custom Cores (`engine/custom_cores`)

> **Status: Experimental / Stubs de ponte**
>
> Os diretórios `ue_ps3_core`, `ue_vita_core` e `ue_wiiu_core` são **stubs experimentais de ponte C++/Rust** que expõem a ABI C do Libretro (`common/libretro.h`) apenas para prototipagem de integração e validação de ABI.

## Como o Universal_Emu executa consoles modernos atualmente

No **Windows x64 (desktop)**, o suporte prático a consoles de geração moderna **não** depende desses stubs experimentais. Em vez disso, o Universal_Emu delega a execução para emuladores **standalone** consolidados:

| Console | Emulador Standalone (Windows Desktop) | Stub Experimental neste diretório |
| :--- | :--- | :--- |
| **PlayStation 3** | **RPCS3** | `ue_ps3_core` |
| **PlayStation Vita** | **Vita3K** | `ue_vita_core` |
| **Wii U** | **Cemu** | `ue_wiiu_core` |
| **Nintendo Switch** | **Ryujinx** *(experimental via launcher)* | *(sem stub C++ dedicado aqui)* |

## Estrutura do diretório

```text
engine/custom_cores/
├── CMakeLists.txt        # Orquestração CMake dos alvos experimentais
├── common/
│   ├── libretro.h        # Cabeçalho padrão da API Libretro
│   └── check_core.cpp    # Utilitário de verificação básica de símbolos/ABI
├── ue_ps3_core/          # Stub experimental de ponte para PS3
├── ue_vita_core/         # Stub experimental de ponte para PS Vita
└── ue_wiiu_core/         # Stub experimental de ponte para Wii U
```

## Avisos importantes

- Estes stubs **não** são emuladores completos nem devem ser usados em produção no lugar de **RPCS3**, **Vita3K**, **Cemu** ou **Ryujinx**.
- Firmware, chaves de descriptografia e jogos pertencem exclusivamente ao usuário e nunca devem ser versionados neste repositório.
