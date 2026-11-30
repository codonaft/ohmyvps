#!/usr/bin/env bash

script_dir=$(realpath "$(dirname "$0")")
cd "${script_dir}"

tmux -f .tmux.conf new-session -s ohmyvps -d || :
sleep 0.5
tmux send-keys -t ohmyvps:0 './04-install.sh' || :
tmux attach-session -t ohmyvps
