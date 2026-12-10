library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all; -- NUM_INIMIGOS, ENEMY_SIZE, ENEMY_SPAWN_FRAMES, VELOCIDADE...

-- =============================================================================
-- modulo_inimigos
--   * Até NUM_INIMIGOS (4) inimigos simultâneos (quadrados ENEMY_SIZE x ENEMY_SIZE).
--   * Nascem periodicamente numa borda aleatória da área jogável (abaixo do HUD),
--     longe do jogador, de outros inimigos e de moedas.
--   * Perseguem o jogador a 2/3 da velocidade dele (ENEMY_VEL_NUM/ENEMY_VEL_DEN):
--     com VELOCIDADE = 4 px/frame o inimigo anda 8 px a cada 3 frames (2, 3, 3).
--   * Inimigo encostou em moeda   -> os dois somem (moeda NÃO conta ponto).
--   * Inimigo encostou em inimigo -> os dois somem (como mísseis/asteroides).
--   * Inimigo encostou no jogador -> inimigo some e gera pulso player_hit de
--     1 ciclo de clock (pronto para a FSM descontar vida / ativar invencibilidade).
--   * Processos separados (mesmo padrão do modulo_moedas):
--       1. proc_lfsr:       gerador pseudoaleatório (50 MHz).
--       2. proc_passo_calc: calcula o passo do frame atual (combinacional).
--       3. proc_passo_reg:  guarda o resto da divisão para o próximo frame.
--       4. proc_inimigos:   movimento, colisões e nascimento (60 Hz).
-- =============================================================================
entity modulo_inimigos is
    generic (
        -- Intervalo (em frames) entre o nascimento de dois inimigos.
        -- Pode ser reduzido no testbench para acelerar a simulação.
        SPAWN_FRAMES : integer := ENEMY_SPAWN_FRAMES
    );
    port (
        clk            : in  std_logic;
        reset          : in  std_logic;
        frame_tick     : in  std_logic;

        -- Posição atual do jogador (vinda do modulo_movimento)
        player_x       : in  std_logic_vector(9 downto 0);
        player_y       : in  std_logic_vector(9 downto 0);

        -- Moedas atuais (vindas do modulo_moedas)
        coins_active   : in  std_logic_vector(NUM_ITEMS-1 downto 0);
        coins_x        : in  array_coord_itens;
        coins_y        : in  array_coord_itens;

        -- Saídas para o Gerador Gráfico
        enemies_active : out std_logic_vector(NUM_INIMIGOS-1 downto 0);
        enemies_x      : out array_coord_inim;
        enemies_y      : out array_coord_inim;

        -- Pulso de 1 ciclo: bit j = '1' -> moeda j foi destruída por um inimigo
        coins_kill     : out std_logic_vector(NUM_ITEMS-1 downto 0);

        -- Pulso de 1 ciclo: '1' -> algum inimigo ativo colidiu com o jogador
        player_hit     : out std_logic
    );
end modulo_inimigos;

architecture logica of modulo_inimigos is

    -- Limites da área jogável para o canto superior esquerdo do inimigo
    constant X_MAX   : integer := 639 - ENEMY_SIZE;  -- 625
    constant Y_MIN   : integer := HUD_HEIGHT;        -- 32 (inimigos não entram no HUD)
    constant Y_MAX   : integer := 479 - ENEMY_SIZE;  -- 465
    constant Y_FAIXA : integer := Y_MAX - Y_MIN;     -- 433

    -- Deslocamento do alvo para mirar no centro do jogador
    constant CENTRO  : integer := (PLAYER_SIZE - ENEMY_SIZE) / 2;

    -- Acumulador de velocidade fracionária: a cada frame soma NUM*VELOCIDADE
    -- e anda (soma / DEN) pixels, guardando o resto para o próximo frame.
    constant SOMA_MAX  : integer := ENEMY_VEL_DEN - 1 + ENEMY_VEL_NUM * VELOCIDADE;
    constant PASSO_MAX : integer := SOMA_MAX / ENEMY_VEL_DEN;

    -- Mesmo motivo do modulo_moedas: faixas separadas para X e Y
    type array_pos_x is array (0 to NUM_INIMIGOS-1) of integer range 0 to 639;
    type array_pos_y is array (0 to NUM_INIMIGOS-1) of integer range 0 to 479;

    -- LFSR de 23 bits (polinômio x^23 + x^18 + 1), diferente do LFSR das moedas
    constant SEMENTE : std_logic_vector(22 downto 0) := "10110100111000101101001";
    signal lfsr      : std_logic_vector(22 downto 0) := SEMENTE;

    -- Registradores de estado dos inimigos
    signal active_reg : std_logic_vector(NUM_INIMIGOS-1 downto 0);
    signal x_reg      : array_pos_x;
    signal y_reg      : array_pos_y;
    signal timer      : integer range 0 to SPAWN_FRAMES-1;
    signal kill_reg   : std_logic_vector(NUM_ITEMS-1 downto 0);
    signal hit_reg    : std_logic;

    -- Velocidade fracionária
    signal acc        : integer range 0 to ENEMY_VEL_DEN-1; -- Resto acumulado
    signal passo      : integer range 0 to PASSO_MAX;       -- Pixels a andar neste frame
    signal resto      : integer range 0 to ENEMY_VEL_DEN-1; -- Resto para o próximo frame

    -- Função puramente sintetizável para checar se |a - b| < d
    function dist_menor(a, b, d : integer) return boolean is
    begin
        if a >= b then
            return (a - b) < d;
        else
            return (b - a) < d;
        end if;
    end function;

    -- Aproxima 'atual' de 'alvo' em no máximo 'p' pixels (sem passar do alvo)
    function aproxima(atual, alvo, p : integer) return integer is
    begin
        if atual < alvo then
            if alvo - atual > p then
                return atual + p;
            else
                return alvo;
            end if;
        elsif atual > alvo then
            if atual - alvo > p then
                return atual - p;
            else
                return alvo;
            end if;
        else
            return atual;
        end if;
    end function;

begin

    -------------------------------------------------------------------------
    -- PROCESSO 1: LFSR (Gerador Pseudoaleatório)
    -------------------------------------------------------------------------
    proc_lfsr: process(clk, reset)
    begin
        if reset = '1' then
            lfsr <= SEMENTE;
        elsif rising_edge(clk) then
            lfsr <= lfsr(21 downto 0) & (lfsr(22) xor lfsr(17));
        end if;
    end process;

    -------------------------------------------------------------------------
    -- PROCESSO 2: Cálculo do passo (combinacional)
    -- passo = (acc + NUM*VELOCIDADE) / DEN  e  resto = (...) mod DEN
    -- A divisão é feita por subtrações sucessivas (laço de tamanho constante),
    -- o que é sintetizável sem precisar de um divisor.
    -------------------------------------------------------------------------
    proc_passo_calc: process(acc)
        variable soma : integer range 0 to SOMA_MAX;
        variable p    : integer range 0 to PASSO_MAX;
    begin
        soma := acc + ENEMY_VEL_NUM * VELOCIDADE;
        p    := 0;
        for k in 1 to PASSO_MAX loop
            if soma >= ENEMY_VEL_DEN then
                soma := soma - ENEMY_VEL_DEN;
                p    := p + 1;
            end if;
        end loop;
        passo <= p;
        resto <= soma;
    end process;

    -------------------------------------------------------------------------
    -- PROCESSO 3: Registro do resto (atualiza a 60 Hz)
    -------------------------------------------------------------------------
    proc_passo_reg: process(clk, reset)
    begin
        if reset = '1' then
            acc <= 0;
        elsif rising_edge(clk) then
            if frame_tick = '1' then
                acc <= resto;
            end if;
        end if;
    end process;

    -------------------------------------------------------------------------
    -- PROCESSO 4: Movimento, colisões e nascimento dos inimigos (60 Hz)
    --   1) Cada inimigo ativo anda 'passo' px em X e em Y rumo ao jogador.
    --   2) Inimigos que se encostam (nas posições novas) somem.
    --   3) Inimigo que encosta numa moeda some junto com ela (coins_kill).
    --   4) Inimigo sobrevivente que encosta no jogador some e dispara player_hit.
    --   5) Nasce no máximo um inimigo por frame, num slot livre.
    -------------------------------------------------------------------------
    proc_inimigos: process(clk, reset)
        variable px, py         : integer range 0 to 1023;
        variable tx, ty         : integer range 0 to 1023;
        variable cx, cy         : integer range 0 to 1023;
        variable rx, ry         : integer range 0 to 1023;
        variable cand_x, cand_y : integer range 0 to 1023;
        variable nx             : array_pos_x;
        variable ny             : array_pos_y;
        variable morre          : std_logic_vector(NUM_INIMIGOS-1 downto 0);
        variable vivo           : std_logic_vector(NUM_INIMIGOS-1 downto 0);
        variable kill_v         : std_logic_vector(NUM_ITEMS-1 downto 0);
        variable hit_v          : std_logic;
        variable tem_livre      : boolean;
        variable slot_livre     : integer range 0 to NUM_INIMIGOS-1;
        variable bloqueado      : boolean;
    begin
        if reset = '1' then
            active_reg <= (others => '0');
            x_reg      <= (others => 0);
            y_reg      <= (others => Y_MIN);
            timer      <= 0;
            kill_reg   <= (others => '0');
            hit_reg    <= '0';

        elsif rising_edge(clk) then
            -- Os pulsos coins_kill e player_hit duram exatamente 1 ciclo de clock
            kill_reg <= (others => '0');
            hit_reg  <= '0';

            if frame_tick = '1' then
                px := to_integer(unsigned(player_x));
                py := to_integer(unsigned(player_y));

                -- Alvo: centro do jogador, limitado à área jogável dos inimigos
                tx := px + CENTRO;
                if tx > X_MAX then
                    tx := X_MAX;
                end if;
                ty := py + CENTRO;
                if ty < Y_MIN then
                    ty := Y_MIN;
                elsif ty > Y_MAX then
                    ty := Y_MAX;
                end if;

                -- 1) Perseguição (8 direções: cada eixo anda de forma independente)
                for i in 0 to NUM_INIMIGOS-1 loop
                    nx(i) := x_reg(i);
                    ny(i) := y_reg(i);
                    if active_reg(i) = '1' then
                        nx(i) := aproxima(x_reg(i), tx, passo);
                        ny(i) := aproxima(y_reg(i), ty, passo);
                    end if;
                end loop;

                morre  := (others => '0');
                kill_v := (others => '0');

                -- 2) Colisão inimigo x inimigo: os dois somem
                --    i vai até NUM_INIMIGOS-2 para evitar iteração vazia de j (Xst:821)
                for i in 0 to NUM_INIMIGOS-2 loop
                    for j in i+1 to NUM_INIMIGOS-1 loop
                        if active_reg(i) = '1' and active_reg(j) = '1' and
                           dist_menor(nx(i), nx(j), ENEMY_SIZE) and
                           dist_menor(ny(i), ny(j), ENEMY_SIZE) then
                            morre(i) := '1';
                            morre(j) := '1';
                        end if;
                    end loop;
                end loop;

                -- 3) Colisão inimigo x moeda: os dois somem
                for i in 0 to NUM_INIMIGOS-1 loop
                    for j in 0 to NUM_ITEMS-1 loop
                        cx := to_integer(unsigned(coins_x(j)));
                        cy := to_integer(unsigned(coins_y(j)));
                        if active_reg(i) = '1' and coins_active(j) = '1' and
                           nx(i) < cx + COIN_SIZE and cx < nx(i) + ENEMY_SIZE and
                           ny(i) < cy + COIN_SIZE and cy < ny(i) + ENEMY_SIZE then
                            morre(i)  := '1';
                            kill_v(j) := '1';
                        end if;
                    end loop;
                end loop;

                -- 4) Colisão inimigo x jogador (AABB):
                --    Apenas inimigos que sobreviveram às etapas 2 e 3 podem atingir
                --    o jogador. Ao encostar, o inimigo é destruído (evita ficar preso
                --    sobre o jogador) e o pulso player_hit avisa a FSM.
                hit_v := '0';
                for i in 0 to NUM_INIMIGOS-1 loop
                    if active_reg(i) = '1' and morre(i) = '0' and
                       nx(i) < px + PLAYER_SIZE and px < nx(i) + ENEMY_SIZE and
                       ny(i) < py + PLAYER_SIZE and py < ny(i) + ENEMY_SIZE then
                        morre(i) := '1';
                        hit_v    := '1';
                    end if;
                end loop;

                vivo := active_reg and not morre;

                -- 5) Busca por slot livre
                tem_livre  := false;
                slot_livre := 0;
                for i in 0 to NUM_INIMIGOS-1 loop
                    if vivo(i) = '0' and not tem_livre then
                        slot_livre := i;
                        tem_livre  := true;
                    end if;
                end loop;

                -- 6) Nascimento de novo inimigo numa borda aleatória
                if tem_livre then
                    if timer = SPAWN_FRAMES-1 then
                        rx := to_integer(unsigned(lfsr(9 downto 0)));
                        if rx > X_MAX then
                            rx := rx - 512;
                        end if;
                        ry := to_integer(unsigned(lfsr(18 downto 10)));
                        if ry > Y_FAIXA then
                            ry := ry - 256;
                        end if;
                        ry := ry + Y_MIN;

                        case lfsr(22 downto 21) is
                            when "00"   => cand_x := rx;    cand_y := Y_MIN; -- Borda de cima
                            when "01"   => cand_x := rx;    cand_y := Y_MAX; -- Borda de baixo
                            when "10"   => cand_x := 0;     cand_y := ry;    -- Borda esquerda
                            when others => cand_x := X_MAX; cand_y := ry;    -- Borda direita
                        end case;

                        -- Longe do jogador
                        bloqueado := dist_menor(cand_x, px, ENEMY_MIN_DIST_PLAYER) and
                                     dist_menor(cand_y, py, ENEMY_MIN_DIST_PLAYER);

                        -- Sem encostar em outro inimigo (folga de um inimigo de distância)
                        for i in 0 to NUM_INIMIGOS-1 loop
                            if vivo(i) = '1' and
                               dist_menor(cand_x, nx(i), 2 * ENEMY_SIZE) and
                               dist_menor(cand_y, ny(i), 2 * ENEMY_SIZE) then
                                bloqueado := true;
                            end if;
                        end loop;

                        -- Sem nascer em cima de uma moeda
                        for j in 0 to NUM_ITEMS-1 loop
                            cx := to_integer(unsigned(coins_x(j)));
                            cy := to_integer(unsigned(coins_y(j)));
                            if coins_active(j) = '1' and
                               cand_x < cx + COIN_SIZE and cx < cand_x + ENEMY_SIZE and
                               cand_y < cy + COIN_SIZE and cy < cand_y + ENEMY_SIZE then
                                bloqueado := true;
                            end if;
                        end loop;

                        if not bloqueado then
                            for i in 0 to NUM_INIMIGOS-1 loop
                                if i = slot_livre then
                                    nx(i) := cand_x;
                                    ny(i) := cand_y;
                                end if;
                            end loop;
                            vivo(slot_livre) := '1';
                            timer            <= 0;
                        else
                            -- Posição ruim: tenta de novo no próximo frame com outro sorteio
                            null;
                        end if;
                    else
                        timer <= timer + 1;
                    end if;
                else
                    -- Todos os slots ocupados: não nasce ninguém e o timer fica em 0
                    timer <= 0;
                end if;

                -- Grava o novo estado
                for i in 0 to NUM_INIMIGOS-1 loop
                    x_reg(i) <= nx(i);
                    y_reg(i) <= ny(i);
                end loop;
                active_reg <= vivo;
                kill_reg   <= kill_v;
                hit_reg    <= hit_v;
            end if;
        end if;
    end process;

    -- Conversão das saídas
    enemies_active <= active_reg;
    coins_kill     <= kill_reg;
    player_hit     <= hit_reg;

    gen_saidas: for i in 0 to NUM_INIMIGOS-1 generate
        enemies_x(i) <= std_logic_vector(to_unsigned(x_reg(i), 10));
        enemies_y(i) <= std_logic_vector(to_unsigned(y_reg(i), 10));
    end generate;

end logica;
