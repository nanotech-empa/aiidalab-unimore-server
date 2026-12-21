#!/bin/bash
set -euo pipefail
[[ $(hostname) == lab-hub && $EUID = 0 ]]
if ! snap list microk8s >/dev/null 2>&1; then
    snap install microk8s --classic --channel=1.35/stable
fi
mk=/snap/bin/microk8s
timeout 420 "$mk" status --wait-ready
"$mk" enable dns hostpath-storage helm3
"$mk" kubectl get nodes
"$mk" kubectl get namespace unimore || "$mk" kubectl create namespace unimore
"$mk" ctr images pull docker.io/aiidalab/full-stack:2026.1034
"$mk" ctr images ls | awk '$1=="docker.io/aiidalab/full-stack:2026.1034" && $3=="sha256:43a327ce49c47ac8ea5b048eb20fbbbf89238c3d8c2dc5592bd1a91346272de6" { ok=1 } END { exit !ok }'
