# BYTE KILLER SEXY — Instalador Windows (Dev & IA)

Instalador completo em PowerShell para Windows 10/11 que configura um ambiente de desenvolvimento e IA com **winget**, instaladores oficiais e fallbacks automáticos.

Ele é **idempotente**: detecta o que já está instalado, não reinstala sem necessidade, continua mesmo quando um app falha e gera logs + relatório no final.

O terminal ganhou identidade própria: **BYTE KILLER SEXY**. A instalação abre com uma splash em ASCII (máscara, varredura de alvos e tag `SEXY`), cada app aparece em um painel com barra de progresso animada e o resultado final vem em um carimbo `BKS` com direito a tinta escorrendo.

```text
  # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
   # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

   ____  __  __  _____   _____     _  __  ___   _      _      _____   ____
  | __ ) \ \/ / |_   _| | ____|   | |/ / |_ _| | |    | |    | ____| |  _ \
  |____/  \__/    |_|   |_____|   |_|\_\ |___| | |___ | |___ |_____| |_| \_\

  [#] S E X Y  //  windows dev + ai installer  //  winget + fallbacks
```

> Toda a arte é **ASCII puro** (sem Unicode), com as cores preto, branco e vermelho do tema. A animação é desligada automaticamente quando a saída não é um terminal (CI, pipe, log) e pode ser desligada manualmente com `-NoAnimation`.

---

## O que é instalado

| Aplicativo | Como instala | Observação |
|---|---|---|
| **winget** (App Installer) | `Microsoft.AppInstaller` | Verificado/instalado automaticamente no início |
| **OpenCode Desktop** | `Anomaly.OpenCode.Desktop` → `SST.OpenCodeDesktop` | App desktop |
| **OpenCode Terminal** | npm `@opencode/cli` → winget → binário standalone | CLI `opencode` |
| **Claude Desktop** | `Anthropic.Claude` | App desktop |
| **Claude Code Terminal** | `Anthropic.ClaudeCode` → instalador nativo → npm | CLI `claude` |
| **Git** | `Git.Git` | Inclui Git Bash |
| **GitHub Desktop** | `GitHub.GitHubDesktop` | Requer login |
| **GitHub CLI** | `GitHub.cli` | Comando `gh` |
| **VS Code** | `Microsoft.VisualStudioCode` | Comando `code` no PATH |
| **Node.js LTS** | `OpenJS.NodeJS.LTS` → `OpenJS.NodeJS` | Inclui npm |
| **Python 3** | `Python.Python.3.14` → 3.13 → 3.12 | Inclui o launcher `py` |
| **Termius** | `Termius.Termius` | SSH/SFTP |
| **Docker Desktop** | `Docker.DockerDesktop` | Requer WSL 2 + virtualização |
| **WinRAR** | `RARLab.WinRAR` | — |
| **WSL 2 + Ubuntu** | `Microsoft.WSL` + recursos do Windows + distro | Pode exigir reinicialização |
| **Google Antigravity IDE** | `Google.AntigravityIDE` | IDE agentica |
| **llama.cpp** | `ggml.llamacpp` | CLI `llama-cli` / `llama-server` |
| **T3 Code** | `T3Tools.T3Code` | Orquestrador de agentes |

### Opcionais (não instalados por padrão)

| Aplicativo | ID | Como habilitar |
|---|---|---|
| Google Antigravity Agent Manager | `Google.Antigravity` | `-Only antigravity-manager` |
| Ollama | `Ollama.Ollama` | `-Only ollama` |
| LM Studio | `ElementLabs.LMStudio` | `-Only lmstudio` |

> **Observação:** "llama" foi interpretado como **llama.cpp**. Se você queria Ollama ou LM Studio, use as entradas opcionais acima.
> "GitHub" instala **GitHub Desktop + GitHub CLI**. "Antigravity" instala a **IDE**; o Agent Manager é opcional.
> "OpenCode" e "Claude" instalam tanto o app desktop quanto o CLI de terminal.

---

## Requisitos

- Windows 10 **1809 (build 17763)** ou superior, ou Windows 11 — **64 bits**
- **PowerShell 5.1** ou superior (já vem no Windows)
- Conexão com a internet
- Cerca de **15 GB** livres (Docker e WSL ocupam bastante espaço)
- Privilégios de **administrador** (o script solicita via UAC)
- **Virtualização habilitada na BIOS/UEFI** para WSL 2 e Docker Desktop

---

## Como usar

1. Mantenha os arquivos juntos na mesma pasta:
   - `ByteKillerSexy.ps1`
   - `apps.json`
   - `ByteKillerSexy.bat`
2. Dê **duplo clique em `ByteKillerSexy.bat`** (forma recomendada).
   Ou abra o PowerShell na pasta e execute:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\ByteKillerSexy.ps1
```

3. Aceite a solicitação de **UAC** (administrador).
4. Aguarde. A instalação pode levar de 15 a 60 minutos, dependendo da internet e do Docker/WSL.
5. Leia o **resumo final**. Se for pedido, **reinicie o computador**.

### Exemplos

```powershell
# Instalar tudo (padrão)
.\ByteKillerSexy.ps1

# Escolher pelo menu
.\ByteKillerSexy.ps1 -Interactive

# Apenas alguns apps
.\ByteKillerSexy.ps1 -Only git,nodejs,vscode

# Tudo, menos Docker e WSL
.\ByteKillerSexy.ps1 -Skip docker,wsl

# Simular sem instalar nada
.\ByteKillerSexy.ps1 -DryRun

# Listar o catálogo
.\ByteKillerSexy.ps1 -List

# Atualizar o que já está instalado
.\ByteKillerSexy.ps1 -Upgrade

# Reinstalar tudo (força)
.\ByteKillerSexy.ps1 -Force

# Instalar WSL com Debian em vez de Ubuntu
.\ByteKillerSexy.ps1 -Only wsl -WslDistro Debian

# Configurar Git junto
.\ByteKillerSexy.ps1 -Only git -GitName "Seu Nome" -GitEmail "voce@exemplo.com"

# Terminal simples, sem animação (útil para CI ou gravação de log)
.\ByteKillerSexy.ps1 -NoAnimation
```

---

## Parâmetros

| Parâmetro | Descrição |
|---|---|
| `-Only <lista>` | Instala apenas os apps indicados (chave, nome, alias ou ID), separados por vírgula |
| `-Skip <lista>` | Pula os apps indicados |
| `-Interactive` | Abre um menu para escolher os apps |
| `-List` | Lista o catálogo e sai |
| `-DryRun` | Simula tudo, sem instalar |
| `-Force` | Reinstala mesmo se já estiver instalado |
| `-Upgrade` | Atualiza os apps já instalados (winget) |
| `-NoElevate` | Não solicita administrador (alguns apps falham) |
| `-NoRestartPrompt` | Não pergunta sobre reinicialização |
| `-NoAnimation` | Desativa a arte e as animações ASCII (modo texto simples) |
| `-Restart` | Reinicia automaticamente ao final, se necessário |
| `-SkipWslDistro` | Instala o WSL 2 sem baixar a distro |
| `-WslDistro <nome>` | Distro WSL (padrão: `Ubuntu`) |
| `-LogDir <pasta>` | Pasta de logs (padrão: `.\logs`) |
| `-AppsFile <arquivo>` | Caminho alternativo para o `apps.json` |
| `-GitName <nome>` | Configura `git config --global user.name` |
| `-GitEmail <email>` | Configura `git config --global user.email` |

---

## Logs e relatório

Ao final, a pasta `logs` contém:

| Arquivo | Conteúdo |
|---|---|
| `install-AAAAMMDD-HHMMSS.log` | Log detalhado, incluindo saída dos instaladores |
| `transcript-*.log` | Transcrição do console |
| `report-*.json` | Relatório estruturado (status, versões, duração) |
| `resumo-*.txt` | Resumo legível |

O script também mostra no console o caminho do log e do relatório.

---

## Pós-instalação (passos manuais)

1. **Reinicie** o computador se o instalador solicitar (WSL/Docker).
2. **Abra um novo terminal** para carregar o PATH atualizado.
3. **WSL:** rode `wsl -d Ubuntu` uma vez para criar seu usuário Linux.
4. **Docker Desktop:** abra, aceite os termos, faça login. Se o grupo `docker-users` foi alterado, faça **logoff e login**.
5. **Claude Code:** rode `claude` e faça login. Verifique com `claude --version`.
6. **OpenCode:** rode `opencode` e autentique com `/connect` ou `opencode auth login`.
7. **GitHub CLI:** `gh auth login`. **GitHub Desktop:** abra e faça login.
8. **Termius:** abra e faça login (opcional).
9. **llama.cpp:** teste `llama-cli --help`. Baixe um modelo GGUF para usar.
10. **VS Code:** teste `code --version`.

> O instalador **não** configura chaves de API, logins ou modelos. Isso é feito por você, com segurança, em cada ferramenta.

---

## Personalização (`apps.json`)

Cada item do catálogo tem o seguinte formato:

```json
{
  "key": "meu-app",
  "name": "Meu App",
  "category": "Ferramentas",
  "method": "winget",
  "ids": ["Fornecedor.MeuApp"],
  "aliases": ["meuapp"],
  "verify": { "type": "command", "command": "meuapp", "args": ["--version"] },
  "installByDefault": true,
  "optional": false,
  "notes": "Descrição curta."
}
```

Campos principais:

- `method`: `winget`, `opencode-cli`, `claude-code`, `wsl` ou `npm`
- `ids`: IDs do winget, tentados em ordem (fallback)
- `package`: pacote npm (para `method: npm` ou `opencode-cli`)
- `altPackages`: pacotes npm alternativos
- `verify`: `command`, `path` ou `winget`
- `installByDefault`: se entra na instalação padrão
- `optional`: aparece como opcional no menu
- `requires`: dependências (ex.: `["nodejs"]`)
- `wingetArgs`: argumentos extras para o winget

Para adicionar um app, basta incluir um novo objeto em `apps.json`. Para instalar só ele:

```powershell
.\ByteKillerSexy.ps1 -Only meu-app
```

---

## Solução de problemas

### "A execução de scripts foi desabilitada neste sistema"
Use o `ByteKillerSexy.bat` ou execute com:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\ByteKillerSexy.ps1
```

### winget não encontrado
- Verifique se o **App Installer** está instalado pela Microsoft Store.
- O script tenta baixar e instalar automaticamente.
- Se falhar, instale manualmente o **App Installer** e execute novamente.

### Erros de origem do winget
```powershell
winget source update
winget source reset --force
winget source update
```

### Docker Desktop não inicia
- Confirme que a **virtualização** está habilitada na BIOS/UEFI.
- Confirme que o **WSL 2** está funcionando: `wsl --status`.
- Execute `wsl --update` e reinicie.
- Verifique se você está no grupo `docker-users` (faça logoff/login).

### Python não aparece no PATH
- Abra um novo terminal.
- Se persistir, adicione manualmente `%LOCALAPPDATA%\Programs\Python\Python314` e `...\Scripts` ao PATH.
- Ou reinstale com `-Only python -Force`.

### npm/Claude Code/OpenCode falham atrás de proxy
Configure o proxy no npm:

```powershell
npm config set proxy http://usuario:senha@proxy:porta
npm config set https-proxy http://usuario:senha@proxy:porta
```

### Instalação interrompida
Rode novamente. O script detecta o que já foi instalado e continua de onde parou:

```powershell
.\ByteKillerSexy.ps1
```

### Antivírus ou política corporativa bloqueando
- Alguns instaladores (Docker, WSL) exigem administrador e podem ser bloqueados por GPO.
- O script não contorna políticas de segurança. Peça liberação ao TI se necessário.

### Códigos de saída
- `0`: concluído (pode haver apps já instalados)
- `1`: uma ou mais falhas, ou erro fatal
- Verifique o log e o relatório para detalhes

---

## Estrutura do projeto

```
sistema/
├── ByteKillerSexy.ps1     # instalador principal
├── apps.json           # catálogo de aplicativos
├── ByteKillerSexy.bat   # atalho para duplo clique
├── README.md           # este arquivo
└── logs/               # gerado em tempo de execução
```

---

## Segurança

- O script usa **winget** e baixa instaladores dos domínios oficiais (Microsoft, Anthropic, OpenCode, GitHub, Google).
- Nenhum dado é enviado para servidores próprios; não há telemetria.
- Revise o código antes de executar em máquinas corporativas.
- Os logins e chaves de API são configurados por você, nas ferramentas oficiais.

---

## Decisões e limitações

- IDs do winget podem mudar com o tempo. O catálogo inclui **fallbacks** e o script tenta métodos alternativos quando disponíveis.
- O script **não** instala drivers, não altera a BIOS e não configura contas de usuário.
- A distro WSL é instalada com `--no-launch`; o primeiro usuário Linux é criado no primeiro `wsl -d Ubuntu`.
- A instalação do Docker Desktop pode exigir reinicialização e login manual.
- Em máquinas sem internet, o script avisa e continua; as falhas aparecem no relatório.
O terminal ganhou identidade própria: **BYTE KILLER SEXY**. A instalação abre com uma splash cinematográfica em ASCII (balaclava + silhuetas de Doberman, correntes, varredura de alvos com efeitos de glitch e tag typewriter), cada app aparece em um painel com borda dupla e barra de progresso com gradiente animado, e o resultado final vem em um carimbo `BKS` bloco com efeito de tinta escorrendo e tagline `[ MISSAO CUMPRIDA ]`.
  [=]=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|[=]
  [#] BYTE KILLER SEXY  //  windows dev + ai installer  //  v2.0
  [=]=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|[=]
> Toda a arte é **ASCII puro** (sem Unicode box-drawing), com as cores preto, branco e vermelho do tema. A animação inclui efeitos de glitch na splash, barra de progresso com gradiente (`.` → `-` → `=` → `#`) e carimbo final com drips. A animação é desligada automaticamente quando a saída não é um terminal (CI, pipe, log) e pode ser controlada com `-NoAnimation` ou `BKS_ANIMATION=on|off`.
