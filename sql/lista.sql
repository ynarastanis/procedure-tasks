-- CONSULTÓRIO DE PSICOLOGIA
-- Banco de Dados II | UNIESP | PostgreSQL

DROP TABLE IF EXISTS prontuarios, sessoes, salas, pacientes, terapeutas, convenios CASCADE;

CREATE TABLE convenios (
    id                    SERIAL PRIMARY KEY,
    nome                  VARCHAR(100) NOT NULL,
    percentual_cobertura  NUMERIC(5,2) NOT NULL
        CHECK (percentual_cobertura BETWEEN 0 AND 100)
);

CREATE TABLE terapeutas (
    id                 SERIAL PRIMARY KEY,
    nome               VARCHAR(150) NOT NULL,
    crp                VARCHAR(20) NOT NULL UNIQUE,
    especialidade      VARCHAR(100),
    email              VARCHAR(150) UNIQUE,
    telefone           VARCHAR(20),
    data_contratacao   DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE pacientes (
    id                SERIAL PRIMARY KEY,
    nome              VARCHAR(150) NOT NULL,
    cpf               VARCHAR(14) NOT NULL UNIQUE,
    data_nascimento   DATE NOT NULL,
    telefone          VARCHAR(20),
    email             VARCHAR(150),
    convenio_id       INTEGER REFERENCES convenios(id),
    data_cadastro     DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE salas (
    id       SERIAL PRIMARY KEY,
    numero   VARCHAR(10) NOT NULL UNIQUE,
    tipo     VARCHAR(50) NOT NULL DEFAULT 'presencial'
        CHECK (tipo IN ('presencial', 'online'))
);

CREATE TABLE sessoes (
    id                SERIAL PRIMARY KEY,
    paciente_id       INTEGER NOT NULL REFERENCES pacientes(id),
    terapeuta_id      INTEGER NOT NULL REFERENCES terapeutas(id),
    sala_id           INTEGER REFERENCES salas(id),
    data_hora         TIMESTAMP NOT NULL,
    duracao_minutos   INTEGER NOT NULL DEFAULT 50,
    status            VARCHAR(20) NOT NULL DEFAULT 'agendada'
        CHECK (status IN ('agendada', 'realizada', 'cancelada', 'falta')),
    valor             NUMERIC(8,2) NOT NULL
);

CREATE TABLE prontuarios (
    id              SERIAL PRIMARY KEY,
    sessao_id       INTEGER NOT NULL UNIQUE REFERENCES sessoes(id),
    anotacoes       TEXT,
    data_registro   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

TRUNCATE prontuarios, sessoes, salas, pacientes, terapeutas, convenios
    RESTART IDENTITY CASCADE;

INSERT INTO convenios (nome, percentual_cobertura) VALUES
    ('Unimed', 80.00),
    ('Hapvida', 70.00),
    ('Bradesco Saúde', 60.00);

INSERT INTO terapeutas (nome, crp, especialidade, email, telefone) VALUES
    ('Helena Prado', 'CRP 13/12345', 'Psicologia Clínica', 'helena.prado@consultorio.local', '83988881111'),
    ('Caio Nunes', 'CRP 13/67890', 'Terapia Cognitivo-Comportamental', 'caio.nunes@consultorio.local', '83988882222');

INSERT INTO pacientes (nome, cpf, data_nascimento, telefone, email, convenio_id) VALUES
    ('Marina Costa', '123.456.789-00', '1994-03-12', '83999991001', 'marina.costa@email.local', 1),
    ('Pedro Almeida', '987.654.321-00', '1988-11-02', '83999991002', 'pedro.almeida@email.local', NULL),
    ('Lívia Ramos', '456.123.789-00', '2001-07-25', '83999991003', 'livia.ramos@email.local', 2);

INSERT INTO salas (numero, tipo) VALUES
    ('101', 'presencial'),
    ('102', 'presencial'),
    ('ON-1', 'online');

INSERT INTO sessoes (paciente_id, terapeuta_id, sala_id, data_hora, status, valor) VALUES
    (1, 1, 1, NOW() + INTERVAL '3 days',  'agendada',  200.00),
    (1, 1, 1, NOW() + INTERVAL '1 day',   'realizada', 200.00),
    (3, 2, 2, NOW() + INTERVAL '2 days',  'cancelada', 200.00),
    (3, 2, 2, NOW() + INTERVAL '4 days',  'falta',     200.00),
    (2, 1, 1, NOW() + INTERVAL '5 days',  'agendada',   60.00),
    (2, 2, 3, NOW() + INTERVAL '6 days',  'agendada',  100.00),
    (3, 1, 3, NOW() + INTERVAL '7 days',  'agendada',  500.00);

CREATE PROCEDURE aplicar_desconto_sessao(
    p_sessao_id  INTEGER,
    p_percentual NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status      VARCHAR(20);
    v_valor       NUMERIC(8,2);
    v_valor_final NUMERIC(8,2);
BEGIN
    SELECT s.status, s.valor
      INTO v_status, v_valor
      FROM sessoes AS s
     WHERE s.id = p_sessao_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Sessão % não encontrada.', p_sessao_id;
    END IF;

    IF v_status <> 'agendada' THEN
        RAISE EXCEPTION
            'Desconto permitido apenas para sessão com status agendada. Status atual: %.',
            v_status;
    END IF;

    IF p_percentual IS NULL OR p_percentual < 1 OR p_percentual > 100 THEN
        RAISE EXCEPTION
            'O percentual de desconto deve estar entre 1 e 100. Valor informado: %.',
            p_percentual;
    END IF;

    v_valor_final := ROUND(v_valor * (1 - (p_percentual / 100)), 2);

    IF v_valor_final < 50.00 THEN
        RAISE EXCEPTION
            'O valor final da sessão ficaria R$ %, abaixo do mínimo de R$ 50,00.',
            v_valor_final;
    END IF;

    UPDATE sessoes AS s
       SET valor = v_valor_final
     WHERE s.id = p_sessao_id;
END;
$$;

CREATE PROCEDURE cadastrar_sessao(
    p_paciente_id  INTEGER,
    p_terapeuta_id INTEGER,
    p_sala_id      INTEGER,
    p_data_hora    TIMESTAMP WITH TIME ZONE,
    p_valor        NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_nova_id INTEGER;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pacientes WHERE id = p_paciente_id) THEN
        RAISE EXCEPTION 'Paciente % não encontrado.', p_paciente_id;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM terapeutas WHERE id = p_terapeuta_id) THEN
        RAISE EXCEPTION 'Terapeuta % não encontrado.', p_terapeuta_id;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM salas WHERE id = p_sala_id) THEN
        RAISE EXCEPTION 'Sala % não encontrada.', p_sala_id;
    END IF;

    IF p_data_hora IS NULL OR p_data_hora < CURRENT_TIMESTAMP THEN
        RAISE EXCEPTION 'A data/hora da sessão não pode ser anterior ao momento atual.';
    END IF;

    IF p_valor IS NULL OR p_valor <= 0 THEN
        RAISE EXCEPTION 'O valor da sessão deve ser maior que zero. Valor informado: %.', p_valor;
    END IF;

    INSERT INTO sessoes (paciente_id, terapeuta_id, sala_id, data_hora, status, valor)
    VALUES (
        p_paciente_id,
        p_terapeuta_id,
        p_sala_id,
        p_data_hora::TIMESTAMP,
        'agendada',
        ROUND(p_valor, 2)
    )
    RETURNING id INTO v_nova_id;
END;
$$;

CREATE PROCEDURE trocar_convenio(
    p_paciente_id      INTEGER,
    p_convenio_novo_id INTEGER
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_convenio_atual INTEGER;
BEGIN
    SELECT p.convenio_id
      INTO v_convenio_atual
      FROM pacientes AS p
     WHERE p.id = p_paciente_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Paciente % não encontrado.', p_paciente_id;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM convenios WHERE id = p_convenio_novo_id) THEN
        RAISE EXCEPTION 'Convênio % não encontrado.', p_convenio_novo_id;
    END IF;

    IF v_convenio_atual IS NOT DISTINCT FROM p_convenio_novo_id THEN
        RAISE EXCEPTION 'O paciente já está vinculado ao convênio %.', p_convenio_novo_id;
    END IF;

    UPDATE pacientes AS p
       SET convenio_id = p_convenio_novo_id
     WHERE p.id = p_paciente_id;
END;
$$;
