# Node (nvm) and Java (SDKMAN) on PATH without loading either manager, so
# shell startup stays fast and non-interactive shells (scripts, `ssh host cmd`)
# find node, the global npm CLIs, java, mvn and gradle. Included by ~/.zshenv
# and ~/.zshrc. The managers themselves load on the first nvm or sdk (~/.zshrc).
export NVM_DIR=$HOME/.nvm
export SDKMAN_DIR=$HOME/.sdkman

# nvm: the bin directory of the default alias (`nvm alias default`, set by the
# first `nvm install`). Only a version number ("26", "v26.1.0") or "node" is
# resolved here; "lts/*" and other aliases wait for nvm to load.
if [[ -r $NVM_DIR/alias/default ]]; then
  _nvm_default=$(<$NVM_DIR/alias/default)
  _nvm_default=${_nvm_default#v}
  case $_nvm_default in
    node | stable) _nvm_dirs=($NVM_DIR/versions/node/v*(NOn/)) ;;
    [0-9]*) _nvm_dirs=($NVM_DIR/versions/node/v${_nvm_default}.*(NOn/) $NVM_DIR/versions/node/v${_nvm_default}(N/)) ;;
    *) _nvm_dirs=() ;;
  esac
  (( $#_nvm_dirs )) && path=("$_nvm_dirs[1]/bin" $path)
  unset _nvm_default _nvm_dirs
fi

# SDKMAN: every installed candidate's current version (java, maven, gradle).
if [[ -d $SDKMAN_DIR/candidates ]]; then
  path=($SDKMAN_DIR/candidates/*/current/bin(N-/) $path)
  [[ -d $SDKMAN_DIR/candidates/java/current ]] && export JAVA_HOME=$SDKMAN_DIR/candidates/java/current
fi
