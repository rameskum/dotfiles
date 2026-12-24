# Node (nvm) and Java (SDKMAN) on PATH without loading either manager, so
# shell startup stays fast and non-interactive shells (scripts, `ssh host cmd`)
# find node, the global npm CLIs, java, mvn and gradle. Included by ~/.zshenv
# and ~/.zshrc. The managers themselves load on the first nvm or sdk (~/.zshrc).
export NVM_DIR=$HOME/.nvm
export SDKMAN_DIR=$HOME/.sdkman

# nvm: the version `nvm use` chose in a parent shell (NVM_BIN), else the bin
# directory of the default alias (`nvm alias default`, set by the
# first `nvm install`). A version number ("26", "v26.1.0"), "node" and the LTS
# aliases ("lts/*", "lts/krypton") are resolved here; others wait for nvm to load.
if [[ ${NVM_BIN-} == $NVM_DIR/versions/* && -d $NVM_BIN ]]; then
  path=("$NVM_BIN" $path)
elif [[ -r $NVM_DIR/alias/default ]]; then
  _nvm_default=$(<$NVM_DIR/alias/default)
  # nvm keeps LTS aliases as files: lts/* -> lts/krypton -> v24.19.0. That is the
  # newest release nvm knows of, maybe not installed, so only its major counts.
  if [[ $_nvm_default == lts/* ]]; then
    repeat 2; do
      if [[ $_nvm_default == lts/* && -r $NVM_DIR/alias/$_nvm_default ]]; then
        _nvm_default=$(<$NVM_DIR/alias/$_nvm_default)
      fi
    done
    _nvm_default=${_nvm_default%%.*}
  fi
  _nvm_default=${_nvm_default#v}
  case $_nvm_default in
    node | stable) _nvm_dirs=($NVM_DIR/versions/node/v*(NnOn/)) ;;
    [0-9]*) _nvm_dirs=($NVM_DIR/versions/node/v${_nvm_default}.*(NnOn/) $NVM_DIR/versions/node/v${_nvm_default}(N/)) ;;
    *) _nvm_dirs=() ;;
  esac
  (( $#_nvm_dirs )) && path=("$_nvm_dirs[1]/bin" $path)
  unset _nvm_default _nvm_dirs
fi

# SDKMAN: every installed candidate (java, maven, gradle) and its *_HOME: the
# version `sdk use` chose in a parent shell, else the current one.
for _sdk_current in $SDKMAN_DIR/candidates/*/current(N-/); do
  _sdk_home=${(U)_sdk_current:h:t}_HOME
  [[ ${(P)_sdk_home-} == ${_sdk_current:h}/* && -d ${(P)_sdk_home-} ]] || export "$_sdk_home=$_sdk_current"
  path=(${(P)_sdk_home}/bin(N-/) $_sdk_current/bin(N-/) $path)
done
unset _sdk_current _sdk_home
