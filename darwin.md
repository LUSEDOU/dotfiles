# Darwin

```console
brew install stow
```


## Everywher

```console
brew install fzf ripgrep sd fd eza nnn
```

## Nodejs

```console
brew install nvm
mkdir ~/.nvm
export NVM_DIR="$HOME/.nvm"
[ -s "/opt/homebrew/opt/nvm/nvm.sh" ] && \. "/opt/homebrew/opt/nvm/nvm.sh"  # This loads nvm
[ -s "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm" ] && \. "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm"  # This loads nvm bash_completion
nvm install node
```

### Install yarn

```console
npm install -g yarn
```

## Neovim

```console
brew install neovim
stow -R neovim
sudo mkdir -p /usr/local/bin
sudo ln -sf "$(command -v nvim)" /usr/local/bin/ex
sudo ln -sf "$(command -v nvim)" /usr/local/bin/vi
sudo ln -sf "$(command -v nvim)" /usr/local/bin/view
sudo ln -sf "$(command -v nvim)" /usr/local/bin/vimdiff
sudo ln -sf "$(command -v nvim)" /usr/local/bin/vim
```

#### Prerequisites

##### Commands

```console
brew install tree-sitter-cli tree-sitter
```

##### Node / Yarn

Go to nodejs[#NodeJs]

## Bash

```console
stow -R bash
```

## Zsh

```console
rm ~/.zshrc
stow -R zsh
brew install starship
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
~/.zshrc
git clone https://github.com/zsh-users/zsh-autosuggestions ${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/plugins/zsh-autosuggestions
git clone https://github.com/zdharma-continuum/fast-syntax-highlighting.git  ${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/fast-syntax-highlighting
```
## Lazygit

```console
brew install lazygit
stow -R lazygit
```
