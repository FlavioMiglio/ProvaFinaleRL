library IEEE;
  use IEEE.STD_LOGIC_1164.all;
  use IEEE.NUMERIC_STD.all;

entity project_reti_logiche is
  port (
    i_clk      : in  STD_LOGIC;
    i_rst      : in  STD_LOGIC;
    i_start    : in  STD_LOGIC;
    i_add      : in  STD_LOGIC_VECTOR(15 downto 0);

    o_done     : out STD_LOGIC;

    o_mem_addr : out STD_LOGIC_VECTOR(15 downto 0);
    i_mem_data : in  STD_LOGIC_VECTOR(7 downto 0);
    o_mem_data : out STD_LOGIC_VECTOR(7 downto 0);
    o_mem_we   : out STD_LOGIC;
    o_mem_en   : out STD_LOGIC
  );
end entity;

architecture Behavioral of project_reti_logiche is
  type STATO is (RST, PR, PRW, PS, VR, VRW, CALC, VWW, DONE);
  type array_coeff is array (0 to 6) of STD_LOGIC_VECTOR(7 downto 0);

  signal state      : STATO;
  signal mem_offset : integer range 0 to 64;
  signal coeff_idx  : integer range 0 to 8;

  signal K     : STD_LOGIC_VECTOR(15 downto 0);
  signal S     : STD_LOGIC;
  signal coeff : array_coeff;

  signal sum_result : signed(17 downto 0);

  signal values_start  : unsigned(15 downto 0);
  signal results_start : unsigned(15 downto 0);

  signal i : integer range 0 to 65536;
  signal j : integer range - 3 to 4;
begin
  process (i_clk, i_rst)
    variable to_write : signed(17 downto 0);
  begin
    if i_rst = '1' then
      state <= RST;
      o_done <= '0';
      o_mem_addr <= (others => '0');
      o_mem_data <= (others => '0');
      o_mem_we <= '0';
      o_mem_en <= '0';

      mem_offset <= 0;
      coeff_idx <= 0;
      values_start <= (others => '0');
      results_start <= (others => '0');
      K <= (others => '0');
      S <= '0';
      sum_result <= (others => '0');
      i <= 0;
      j <= - 3;

    elsif rising_edge(i_clk) then
      if i_start = '1' then
        case state is
          when RST =>
            state <= PR;
            mem_offset <= 0;
            coeff_idx <= 0;
            values_start <= to_unsigned(17, 16) + unsigned(i_add);
            K <= (others => '0');
            S <= '0';
            sum_result <= (others => '0');
            i <= 0;

          when PR => -- Parameter Read
            o_mem_addr <= std_logic_vector(unsigned(i_add) + mem_offset);
            o_mem_en <= '1';
            state <= PRW;

          when PRW => -- Parameter Read Wait
            state <= PS;

          when PS => -- Parameter Save
            mem_offset <= mem_offset + 1;
            if mem_offset = 0 then -- K1 (MSB)
              K(15 downto 8) <= i_mem_data;
              K(7 downto 0) <= (others => '0');
              state <= PR;
            elsif mem_offset = 1 then -- K2 (LSB)
              K(7 downto 0) <= i_mem_data;
              state <= PR;
            elsif mem_offset = 2 then -- S (filter order)
              S <= i_mem_data(0);
              if i_mem_data(0) = '1' then
                mem_offset <= 10;
              end if;
              state <= PR;
            elsif mem_offset > 2 and coeff_idx < 7 then -- C1-C14
              coeff(coeff_idx) <= i_mem_data;
              coeff_idx <= coeff_idx + 1;
              state <= PR;
            else -- Finished reading parameters
              results_start <= unsigned(K) + values_start;
              i <= 0;
              sum_result <= (others => '0');
              j <= - 3;
              state <= VR;
            end if;
            o_mem_en <= '0';

          when VR => -- Value Read
            o_mem_addr <= std_logic_vector(values_start + i + j);
            o_mem_we <= '0';
            o_mem_en <= '1';
            state <= VRW;

          when VRW => -- Value Read Wait
            state <= CALC;

          when CALC => -- Accumulate and Normalize
            if j = 4 then
              -- Normalize: 1/12 ~= 1/16 + 1/64 + 1/256 + 1/1024 (order 3)
              --            1/60 ~= 1/64 + 1/1024                (order 5)
              if S = '0' then -- Order 3
                to_write := shift_right(sum_result, 4)
                  + shift_right(sum_result, 6)
                  + shift_right(sum_result, 8)
                  + shift_right(sum_result, 10);
                if sum_result(17) = '1' then
                  to_write := to_write + 4;
                end if;
              else -- Order 5
                to_write := shift_right(sum_result, 6)
                  + shift_right(sum_result, 10);
                if sum_result(17) = '1' then
                  to_write := to_write + 2;
                end if;
              end if;

              -- Saturate to signed 8-bit range [-128, 127]
              if to_write < - 128 then
                o_mem_data <= std_logic_vector(to_signed(- 128, 8));
              elsif to_write > 127 then
                o_mem_data <= std_logic_vector(to_signed(127, 8));
              else
                o_mem_data <= std_logic_vector(to_write(7 downto 0));
              end if;

              o_mem_addr <= std_logic_vector(results_start + i);
              o_mem_we <= '1';
              o_mem_en <= '1';
              i <= i + 1;
              j <= - 3;
              sum_result <= (others => '0');
              state <= VWW;
            else
              if (i + j) >= 0 and (i + j) < to_integer(unsigned(K))
                 and (S = '1' or (j > - 3 and j < 3)) then
                sum_result <= sum_result + (signed(i_mem_data) * signed(coeff(j + 3)));
              end if;
              o_mem_en <= '0';
              j <= j + 1;
              state <= VR;
            end if;

          when VWW => -- Value Write Wait
            if i >= to_integer(unsigned(K)) then
              state <= DONE;
            else
              state <= VR;
            end if;

          when DONE =>
            o_mem_we <= '0';
            o_done <= '1';
        end case;
      elsif i_start = '0' then
        o_done <= '0';
        state <= RST;
      end if;
    end if;
  end process;

end architecture;
