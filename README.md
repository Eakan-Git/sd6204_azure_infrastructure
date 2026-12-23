# sd6204_azure_infrastructure

Azure part of the SD6204 assignment. The app code is in [sd6204_msa](https://github.com/Eakan-Git/sd6204_msa).

| Path | What it does |
|---|---|
| `terraform/` | Resource group, VNet, ACR and a 2-node AKS cluster in Korea Central |
| `azure-pipelines.yml` | Builds frontend and backend, pushes them to ACR tagged with the short commit SHA, deploys to AKS |
| `k8s/` | Frontend, backend and Mongo (4 GiB disk) in namespace `msa-azure` |
| `monitoring/values.yaml` | Prometheus and Grafana for AKS, scraping the Todo backend |

## Before you start

1. Azure account with an active subscription, where you are **Owner** (Terraform assigns roles).
2. [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli), Terraform, kubectl and helm.
3. At least 4 free vCPUs in Korea Central, and `Standard_D2s_v4` allowed there. Check after `az login`:

   ```
   az vm list-usage --location koreacentral -o table
   az vm list-skus --location koreacentral --size Standard_D2s_v4 -o table
   ```

   If the size is restricted, set `node_vm_size` to another 2 vCPU / 8 GB size. AKS does not support B-series here.
4. A free ACR name: `az acr check-name --name sd6204msa`. If it is taken, change it in both
   `terraform/variables.tf` (`acr_name`) and `azure-pipelines.yml` (`acrName`).
5. An Azure DevOps organization (<https://dev.azure.com>) with a private project.
6. A Linux machine for the self-hosted build agent, for example WSL Ubuntu. It needs git, Docker, Azure CLI and kubectl,
   and its user must be able to run `docker`. The pipeline does not use Microsoft-hosted agents.

## 1. Create the infrastructure

This starts costing money: nodes, disks, load balancer and ACR.

```
az login
az account set --subscription "<subscription name or id>"
cd terraform
export TF_VAR_webhook_cidrs=$(gh api meta --jq '[.hooks[] | select(contains(":")|not)]')
terraform init
terraform apply
az aks get-credentials --resource-group sd6204 --name sd6204
kubectl get nodes
```

If Terraform says `subscription_id` is missing, set the `ARM_SUBSCRIPTION_ID` environment variable.

## 2. Set up the pipeline

First connect the agent. In Azure DevOps, go to Organization settings > Agent pools > Default > New agent > Linux, and
follow the steps shown there. Then start it with `./run.sh` in the agent folder and keep it running. The pipeline uses the
`Default` pool, and runs wait in the queue while no agent is online.

In the Azure DevOps project, go to Project settings > Service connections and create two. The names must match:

| Name | Type | Settings |
|---|---|---|
| `azure` | Azure Resource Manager | App registration (automatic), workload identity federation, resource group `sd6204` |
| `github` | GitHub | Sign in to the account that can read `sd6204_msa` |

Then Pipelines > New pipeline > GitHub > this repo > Existing YAML file > `/azure-pipelines.yml` > Run.
The first run asks for permission to use the service connections and the agent pool.

Later runs start by hand, or on a push that changes `k8s/` or `azure-pipelines.yml`. A push to `sd6204_msa` does
**not** start it: Azure Pipelines does not support triggers from a second GitHub repo.

Check the result, then open the frontend's `EXTERNAL-IP` over http:

```
kubectl -n msa-azure get pods,pvc,svc
```

## 3. Install monitoring

From the repo root:

```
helm upgrade --install kube-prometheus-stack kube-prometheus-stack --repo https://prometheus-community.github.io/helm-charts --version 96.9.2 -n monitoring --create-namespace -f monitoring/values.yaml --timeout 10m
kubectl -n monitoring port-forward svc/kube-prometheus-stack-prometheus 9090:9090
kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3002:80
```

Run each port-forward in its own terminal. Prometheus targets: <http://localhost:9090/targets>.
Grafana: <http://localhost:3002>, user `admin`. PowerShell command for the password:

```powershell
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((kubectl -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath="{.data.admin-password}")))
```

## Clean up

`terraform destroy` in `terraform/`. The load balancer and the Mongo and Prometheus disks are deleted with the cluster.
Then stop the agent and remove it from the `Default` pool.
