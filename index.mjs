import mysql from 'mysql2/promise';

// Pool criado fora do handler: reaproveitado entre invocacoes da mesma Lambda
let pool;
let tabelaPronta = false;

function getPool() {
  if (!pool) {
    pool = mysql.createPool({
      host: process.env.DB_HOST,
      user: process.env.DB_USER,
      password: process.env.DB_PASS,
      database: process.env.DB_NAME,
      connectionLimit: 2,
      ssl: 'Amazon RDS' // conexao criptografada (TLS) com o certificado da AWS
    });
  }
  return pool;
}

async function prepararTabela(db) {
  if (tabelaPronta) return;
  await db.query(`CREATE TABLE IF NOT EXISTS pastilhas (
    id INT AUTO_INCREMENT PRIMARY KEY,
    codigo VARCHAR(30) NOT NULL UNIQUE,
    descricao VARCHAR(120) NOT NULL,
    fabricante VARCHAR(60),
    quantidade INT NOT NULL DEFAULT 0,
    criado_em TIMESTAMP DEFAULT CURRENT_TIMESTAMP
  )`);
  tabelaPronta = true;
}

function resposta(status, corpo) {
  return {
    statusCode: status,
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(corpo)
  };
}

export const handler = async (event) => {
  const metodo = event.requestContext?.http?.method;
  const id = event.pathParameters?.id;

  try {
    const db = getPool();
    await prepararTabela(db);

    if (metodo === 'GET' && id) {
      const [linhas] = await db.query('SELECT * FROM pastilhas WHERE id = ?', [id]);
      if (linhas.length === 0) return resposta(404, { erro: 'Pastilha nao encontrada' });
      return resposta(200, linhas[0]);
    }

    if (metodo === 'GET') {
      const [linhas] = await db.query('SELECT * FROM pastilhas ORDER BY id');
      return resposta(200, linhas);
    }

    if (metodo === 'POST') {
      let dados;
      try {
        const texto = event.isBase64Encoded ? Buffer.from(event.body, 'base64').toString() : event.body;
        dados = JSON.parse(texto || '{}');
      } catch {
        return resposta(400, { erro: 'Corpo da requisicao nao e um JSON valido' });
      }

      const { codigo, descricao, fabricante = null, quantidade = 0 } = dados;
      if (!codigo || !descricao) return resposta(400, { erro: 'Campos codigo e descricao sao obrigatorios' });
      if (!Number.isInteger(quantidade) || quantidade < 0) return resposta(400, { erro: 'quantidade deve ser um inteiro >= 0' });

      try {
        const [r] = await db.query(
          'INSERT INTO pastilhas (codigo, descricao, fabricante, quantidade) VALUES (?, ?, ?, ?)',
          [codigo, descricao, fabricante, quantidade]
        );
        return resposta(201, { id: r.insertId, codigo, descricao, fabricante, quantidade });
      } catch (e) {
        if (e.code === 'ER_DUP_ENTRY') return resposta(409, { erro: 'Ja existe pastilha com esse codigo' });
        throw e;
      }
    }

    return resposta(405, { erro: 'Metodo nao suportado' });
  } catch (e) {
    console.error(e);
    return resposta(500, { erro: 'Erro interno no servidor' });
  }
};
