# API de estoque de pastilhas na AWS

Trabalho final de Computação em Nuvem (UniSenai Florianópolis, 2026).

Equipe: Arthur S, Arthur D, Inácio, Kauã e Pablo.

API REST que cadastra e consulta pastilhas de corte da DDA Metalúrgica. Roda na AWS com API Gateway (HTTP API), AWS Lambda (Node.js 20) e Amazon RDS for MySQL.

## Arquivos

- `index.mjs`: código da Lambda (rotas e conexão com o MySQL)
- `implantacao.sh`: comandos do CloudShell que criam toda a infraestrutura
- `package.json`: dependência do projeto (mysql2)
- `relatorio-tecnico.pdf`: relatório entregue no AVA

## Rotas

| Método | Rota | O que faz |
|---|---|---|
| POST | `/pastilhas` | Cadastra uma pastilha |
| GET | `/pastilhas` | Lista todas |
| GET | `/pastilhas/{id}` | Busca uma pelo id |

Exemplo de corpo do POST:

```json
{ "codigo": "CNMG120408", "descricao": "Pastilha de torneamento", "fabricante": "Sandvik", "quantidade": 40 }
```

URL da API: `https://tth99p9797.execute-api.us-east-1.amazonaws.com` (só responde com o Learner Lab ligado, porque o banco desliga quando a sessão acaba).

## Como montar de novo

1. Abrir o CloudShell na região us-east-1 dentro do Learner Lab.
2. Criar a pasta `~/api-estoque` e colocar o `index.mjs` nela.
3. Rodar `bash implantacao.sh`.

A senha do banco é gerada pelo script e não fica salva no repositório.
