
-- VHDL-2008

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity async_fifo_tb is
end entity;

architecture sim of async_fifo_tb is
  -- === Match your DUT generics ===
  constant DATA_WIDTH_GENERIC    : positive := 8;
  constant ADDRESS_DEPTH_GENERIC : positive := 4;   -- depth = 2**ADDRESS_DEPTH_GENERIC

  -- === Clocks and timing ===
  constant WR_CLK_T : time := 10 ns;  -- 100 MHz
  constant RD_CLK_T : time := 14 ns;  -- ~71.43 MHz

  -- === How many items to push / pop ===
  constant NUM_WORDS : natural := 32;

  -- === UUT ports ===
  signal reset_in    : std_logic := '0';
  signal full_out    : std_logic;
  signal empty_out   : std_logic;

  signal wr_clk_in   : std_logic := '0';
  signal wr_en_in    : std_logic := '0';
  signal wr_data_in  : std_logic_vector(DATA_WIDTH_GENERIC-1 downto 0) := (others => '0');

  signal rd_clk_in   : std_logic := '0';
  signal rd_en_in    : std_logic := '0';
  signal rd_data_out : std_logic_vector(DATA_WIDTH_GENERIC-1 downto 0);

begin
  --------------------------------------------------------------------------
  -- UUT
  --------------------------------------------------------------------------
  uut: entity work.async_fifo
    generic map (
      DATA_WIDTH_GENERIC    => DATA_WIDTH_GENERIC,
      ADDRESS_DEPTH_GENERIC => ADDRESS_DEPTH_GENERIC
    )
    port map (
      -- System
      reset_in    => reset_in,
      full_out    => full_out,
      empty_out   => empty_out,
      -- Write
      wr_clk_in   => wr_clk_in,
      wr_en_in    => wr_en_in,
      wr_data_in  => wr_data_in,
      -- Read
      rd_clk_in   => rd_clk_in,
      rd_en_in    => rd_en_in,
      rd_data_out => rd_data_out
    );

  --------------------------------------------------------------------------
  -- Clock generators (unrelated)
  --------------------------------------------------------------------------
  wr_clk_in <= not wr_clk_in after WR_CLK_T/2;
  rd_clk_in <= not rd_clk_in after RD_CLK_T/2;

  --------------------------------------------------------------------------
  -- Reset (ACTIVE-HIGH)
  --------------------------------------------------------------------------
  reset_proc : process
  begin
    reset_in <= '1';
    wait for 50 ns;                -- hold reset a bit
    reset_in <= '0';
    wait;
  end process;

  --------------------------------------------------------------------------
  -- Write driver (one-cycle pulses; waits if FULL)
  -- Writes 0..NUM_WORDS-1
  --------------------------------------------------------------------------
  write_proc : process
    variable i : natural := 0;
  begin
    -- Wait for reset deassertion
    wait until reset_in = '0';
    -- Small delay so clocks run a bit
    wait for 20 ns;

    while i < NUM_WORDS loop
      -- Wait for a write clock edge
      wait until rising_edge(wr_clk_in);
      -- If full, just idle this cycle and try again
      if full_out = '1' then
        wr_en_in <= '0';
      else
        -- Drive data and pulse wr_en for one cycle
        wr_data_in <= std_logic_vector(to_unsigned(i, DATA_WIDTH_GENERIC));
        wr_en_in   <= '1';
        wait until rising_edge(wr_clk_in);
        wr_en_in   <= '0';
        i := i + 1;
      end if;
    end loop;

    -- Done writing
    wait;
  end process;

  --------------------------------------------------------------------------
  -- Read driver (one-cycle pulses; waits if EMPTY)
  -- Reads NUM_WORDS items and prints them
  --------------------------------------------------------------------------
  read_proc : process
    variable got : natural := 0;
  begin
    -- Wait for reset deassertion and give writer a head start
    wait until reset_in = '0';
    wait for 200 ns;

    while got < NUM_WORDS loop
      -- Wait for a read clock edge
      wait until rising_edge(rd_clk_in);
      if empty_out = '1' then
        rd_en_in <= '0';
      else
        -- Pulse read enable for one cycle
        rd_en_in <= '1';
        -- Sample and print on the NEXT read clock (safe for registered outputs)
        wait until rising_edge(rd_clk_in);
        report "READ[" & integer'image(got) & "] = 0x" & to_hstring(rd_data_out);
        rd_en_in <= '0';
        got := got + 1;
      end if;
    end loop;

    -- Optional: check empty asserted after draining
    wait until rising_edge(rd_clk_in);
    if empty_out /= '1' then
      report "Warning: FIFO not empty after reads" severity warning;
    else
      report "Done: Read " & integer'image(NUM_WORDS) & " items.";
    end if;

    -- Stop sim after a short wait
    wait for 100 ns;
    report "Simulation finished." severity note;
    std.env.stop;
    wait;
  end process;

end architecture;
