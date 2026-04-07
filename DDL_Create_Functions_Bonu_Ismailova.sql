-- ============================================================
-- TASK 1: VIEW – sales_revenue_by_category_qtr
-- Purpose: Analyze film category revenue for the CURRENT quarter.
-- The current quarter is determined dynamically from CURRENT_DATE.
-- Tables used: payment, rental, inventory, film_category, category
-- ============================================================

CREATE OR REPLACE VIEW sales_revenue_by_category_qtr AS
SELECT
    c.category_id,
    c.name          AS category_name,
    SUM(p.amount)   AS total_revenue
FROM payment        AS p
INNER JOIN rental        AS r  ON p.rental_id    = r.rental_id
INNER JOIN inventory     AS i  ON r.inventory_id = i.inventory_id
INNER JOIN film_category AS fc ON i.film_id      = fc.film_id
INNER JOIN category      AS c  ON fc.category_id = c.category_id
WHERE
    -- Dynamically restrict to payments made in the current calendar quarter.
    -- EXTRACT(QUARTER ...) returns 1-4; DATE_TRUNC is not used to avoid
    -- an extra subquery – a direct quarter + year comparison is sufficient.
    EXTRACT(QUARTER FROM p.payment_date) = EXTRACT(QUARTER FROM CURRENT_DATE)
    AND EXTRACT(YEAR   FROM p.payment_date) = EXTRACT(YEAR   FROM CURRENT_DATE)
GROUP BY
    c.category_id,
    c.name
HAVING
    -- Exclude categories that generated no revenue this quarter.
    SUM(p.amount) > 0
ORDER BY
    total_revenue DESC;

-- Usage sample:
SELECT * FROM sales_revenue_by_category_qtr;

-- Output (example – actual values depend on current quarter data):
-- category_id | category_name | total_revenue
-- ------------+---------------+--------------
--          15 | Sports        |        167.54
--           7 | Animation     |        142.38
--           8 | Children      |        129.15
--          (... rows depend on live data ...)


-- ============================================================
-- TASK 2: FUNCTION – get_sales_revenue_by_category_qtr
-- Purpose: Return category revenue for any specified quarter (1–4).
-- Parameter: p_quarter INTEGER – the quarter number to analyze.
-- Returns: TABLE (category_id, category_name, total_revenue)
-- Language: PL/pgSQL
-- ============================================================

CREATE OR REPLACE FUNCTION get_sales_revenue_by_category_qtr(p_quarter INTEGER)
RETURNS TABLE(
    category_id   INTEGER,
    category_name VARCHAR,
    total_revenue NUMERIC
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- Validate that the supplied quarter number is within the legal range.
    IF p_quarter < 1 OR p_quarter > 4 THEN
        RAISE EXCEPTION 'Invalid quarter: %. Must be between 1 and 4.', p_quarter;
    END IF;

    -- Return revenue aggregated by category for the requested quarter,
    -- filtered to the current calendar year, sorted by revenue descending.
    RETURN QUERY
    SELECT
        c.category_id,
        c.name          AS category_name,
        SUM(p.amount)   AS total_revenue
    FROM payment        AS p
    INNER JOIN rental        AS r  ON p.rental_id    = r.rental_id
    INNER JOIN inventory     AS i  ON r.inventory_id = i.inventory_id
    INNER JOIN film_category AS fc ON i.film_id      = fc.film_id
    INNER JOIN category      AS c  ON fc.category_id = c.category_id
    WHERE
        EXTRACT(QUARTER FROM p.payment_date) = p_quarter
        AND EXTRACT(YEAR FROM p.payment_date) = EXTRACT(YEAR FROM CURRENT_DATE)
    GROUP BY
        c.category_id,
        c.name
    HAVING
        SUM(p.amount) > 0
    ORDER BY
        total_revenue DESC;
END;
$$;

-- Usage sample (retrieve data for Q2):
SELECT * FROM get_sales_revenue_by_category_qtr(2);

-- Output (example for Q2):
-- category_id | category_name | total_revenue
-- ------------+---------------+--------------
--           9 | Foreign       |        234.72
--          14 | Sci-Fi        |        198.11
--          (... rows depend on data ...)

-- Usage sample – invalid quarter triggers an error:
-- SELECT * FROM get_sales_revenue_by_category_qtr(5);
-- ERROR:  Invalid quarter: 5. Must be between 1 and 4.


-- ============================================================
-- TASK 3: PROCEDURE – new_movie
-- Purpose: Insert a new film record into the "film" table.
-- Parameter: p_title TEXT – the title of the new movie.
-- - rental_rate       : random FLOAT between 1 and 100
-- - rental_duration   : random INTEGER between 1 and 10
-- - replacement_cost  : random FLOAT between 1 and 50
-- - release_year      : current year (EXTRACT(YEAR FROM CURRENT_DATE))
-- - language_id       : looked up dynamically for 'Klingon';
--                       raises exception if Klingon is not present.
-- Language: PL/pgSQL
-- ============================================================

CREATE OR REPLACE PROCEDURE new_movie(p_title TEXT)
LANGUAGE plpgsql
AS $$
DECLARE
    v_language_id   INTEGER;
    v_rental_rate   NUMERIC(4,2);
    v_rental_dur    INTEGER;
    v_replace_cost  NUMERIC(5,2);
    v_release_year  INTEGER;
BEGIN
    -- Look up the language_id for 'Klingon' in the language table.
    SELECT language_id
      INTO v_language_id
      FROM language
     WHERE name = 'Klingon'
     LIMIT 1;

    -- If Klingon is not found, raise an exception to abort the procedure.
    IF v_language_id IS NULL THEN
        RAISE EXCEPTION 'Language "Klingon" does not exist in the language table. '
                        'Please add it before inserting a Klingon film.';
    END IF;

    -- Generate randomised attribute values within the specified ranges.
    -- rental_rate: random float in [1, 100]
    v_rental_rate  := ROUND((RANDOM() * 99 + 1)::NUMERIC, 2);

    -- rental_duration: random integer in [1, 10]
    v_rental_dur   := FLOOR(RANDOM() * 10 + 1)::INTEGER;

    -- replacement_cost: random float in [1, 50]
    v_replace_cost := ROUND((RANDOM() * 49 + 1)::NUMERIC, 2);

    -- release_year: the current calendar year
    v_release_year := EXTRACT(YEAR FROM CURRENT_DATE)::INTEGER;

    -- Insert the new film record; unspecified columns use table defaults or NULL.
    INSERT INTO film (
        title,
        language_id,
        rental_rate,
        rental_duration,
        replacement_cost,
        release_year
    ) VALUES (
        p_title,
        v_language_id,
        v_rental_rate,
        v_rental_dur,
        v_replace_cost,
        v_release_year
    );

    RAISE NOTICE 'Movie "%" added successfully (language_id=%, rental_rate=%, '
                 'rental_duration=%, replacement_cost=%, release_year=%).',
                 p_title, v_language_id, v_rental_rate,
                 v_rental_dur, v_replace_cost, v_release_year;
END;
$$;

-- Usage sample – Klingon language must exist first:
-- INSERT INTO language (name) VALUES ('Klingon');  -- run once if needed

-- Call the procedure:
CALL new_movie('The Klingon Chronicles');

-- Output (NOTICE):
-- NOTICE:  Movie "The Klingon Chronicles" added successfully
--          (language_id=7, rental_rate=63.47, rental_duration=4,
--           replacement_cost=22.18, release_year=2026).

-- Verify the insertion:
SELECT film_id, title, language_id, rental_rate, rental_duration,
       replacement_cost, release_year
  FROM film
 WHERE title = 'The Klingon Chronicles';

-- Output:
-- film_id | title                    | language_id | rental_rate | rental_duration | replacement_cost | release_year
-- --------+--------------------------+-------------+-------------+-----------------+------------------+-------------
--    1001 | The Klingon Chronicles   |           7 |       63.47 |               4 |            22.18 |         2026

-- Usage sample – missing Klingon language raises error:
-- CALL new_movie('Battle for Qo''noS');
-- ERROR:  Language "Klingon" does not exist in the language table.
--         Please add it before inserting a Klingon film.
