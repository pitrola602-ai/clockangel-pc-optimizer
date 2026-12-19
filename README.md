# ClockAngel PC Optimizer

Otimizador de PC em **PowerShell + WPF** (tema escuro, interface em PT-BR) focado em limpeza segura, monitoramento em tempo real e ajustes rápidos do Windows.

> Projeto local/portátil: roda como script `.ps1` (sem instalador).

## Recursos

- **Dashboard** com pontuação rápida, recomendações e métricas ao vivo (CPU / RAM / Disco).
- **Monitor em tempo real** (CPU/RAM/Disco/GPU) atualizado em background (não trava a UI).
- **Limpeza/otimização** (temp do usuário/Windows, lixeira, cache básico) com modos (Rápido/Completo/Jogo).
- **Rede**: flush DNS, reset leve de rede.
- **Segurança**: checagens rápidas (Defender/firewall/UAC) e status.
- **Inicialização**: listar/desativar itens de startup.
- **Drivers/GPU**: detecta a GPU e abre os links oficiais de atualização (NVIDIA/AMD/Intel) + atalho para Driver Booster.
- **CMD/Utilitários**: atalhos para ferramentas úteis do Windows.
- **Temas** (Azul/Vermelho/Verde/Roxo) com UI consistente + animações suaves do mouse (ondas).
- Mascote pixel animado no log de atividade (muda por tema).

## Requisitos

- Windows 10/11
- PowerShell 5.1+ (já vem no Windows) ou PowerShell 7
- Permissão para executar scripts (`ExecutionPolicy`) — o launcher `.bat` já usa `-ExecutionPolicy Bypass`

## Como rodar

### Opção 1 (recomendada)
Dê duplo clique em:

- `Abrir Clock Angel PC Optimizer.bat`

### Opção 2 (PowerShell)
Dentro da pasta do projeto:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\ClockAngel-PC-Optimizer.ps1
```

> Algumas ações (limpeza de pastas do sistema, ajustes avançados) podem pedir execução como Administrador.

## Estrutura

```text
pc-optimizer/
  ClockAngel-PC-Optimizer.ps1   # app principal (WPF)
  Abrir Clock Angel PC Optimizer.bat
  assets/                       # imagens (pets/ícones)
  reg/                          # arquivos .reg auxiliares (quando usados)
  README.md
```

## Publicar no GitHub (passo a passo)

Como este PC não tem `git` instalado no momento, use uma das opções abaixo.

### Opção A — GitHub Desktop (mais fácil)
1. Instale o **GitHub Desktop**: https://desktop.github.com/
2. Abra o GitHub Desktop e faça login na sua conta GitHub.
3. **File → Add local repository…** e selecione a pasta `pc-optimizer`.
   - Se ele disser que não é um repositório, clique em **“create a repository”**.
4. Confira os arquivos (o `.gitignore` já evita os arquivos temporários de patch).
5. Escreva uma mensagem de commit (ex.: `feat: primeira versão do ClockAngel PC Optimizer`) e clique **Commit to main**.
6. Clique **Publish repository** (escolha nome, descrição e se será Público/Privado).

### Opção B — Git (linha de comando)
1. Instale o Git for Windows: https://git-scm.com/download/win (depois reabra o terminal).
2. No PowerShell, dentro da pasta do projeto:

```powershell
cd "C:\Users\Irmaos Ursos\pc-optimizer"
git init
git add .
git commit -m "feat: primeira versão do ClockAngel PC Optimizer"
```

3. Crie um repositório vazio no GitHub (no site): https://github.com/new (sem README/.gitignore, pra não conflitar).
4. Conecte e envie (substitua pela URL do seu repo):

```powershell
git branch -M main
git remote add origin https://github.com/SEU-USUARIO/clockangel-pc-optimizer.git
git push -u origin main
```

> Dica: se pedir login, use o navegador (Git Credential Manager) ou um Personal Access Token.

## Segurança / observações

- O app executa apenas ações locais do Windows (limpeza de pastas conhecidas e comandos de sistema). Revise o código antes de usar.
- Não há coleta/ envio de dados.

## Licença

Defina a licença que preferir (ex.: MIT) adicionando um arquivo `LICENSE`.
