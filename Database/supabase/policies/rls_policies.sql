-- rls_policies.sql
-- ARTCUT Row-Level Security Policies
--
-- P0 SECURITY REQUIREMENT: Artist A cannot read Artist B's rows on ANY table.
-- 100% RLS policy test coverage required before v1 launch.

-- Artists: users can only read/update their own profile
CREATE POLICY artists_select ON artists
    FOR SELECT USING (auth.uid() = id);

CREATE POLICY artists_update ON artists
    FOR UPDATE USING (auth.uid() = id)
    WITH CHECK (auth.uid() = id);

-- Projects: scoped to owning artist
CREATE POLICY projects_select ON projects
    FOR SELECT USING (artist_id = auth.uid());

CREATE POLICY projects_insert ON projects
    FOR INSERT WITH CHECK (artist_id = auth.uid());

CREATE POLICY projects_update ON projects
    FOR UPDATE USING (artist_id = auth.uid())
    WITH CHECK (artist_id = auth.uid());

CREATE POLICY projects_delete ON projects
    FOR DELETE USING (artist_id = auth.uid());

-- Takes: scoped via project ownership
CREATE POLICY takes_select ON takes
    FOR SELECT USING (
        project_id IN (SELECT id FROM projects WHERE artist_id = auth.uid())
    );

CREATE POLICY takes_insert ON takes
    FOR INSERT WITH CHECK (
        project_id IN (SELECT id FROM projects WHERE artist_id = auth.uid())
    );

CREATE POLICY takes_delete ON takes
    FOR DELETE USING (
        project_id IN (SELECT id FROM projects WHERE artist_id = auth.uid())
    );

-- Training signals: scoped via project ownership
CREATE POLICY training_signals_select ON training_signals
    FOR SELECT USING (
        project_id IN (SELECT id FROM projects WHERE artist_id = auth.uid())
    );

CREATE POLICY training_signals_insert ON training_signals
    FOR INSERT WITH CHECK (
        project_id IN (SELECT id FROM projects WHERE artist_id = auth.uid())
    );

-- Model versions: scoped to owning artist
CREATE POLICY model_versions_select ON model_versions
    FOR SELECT USING (artist_id = auth.uid());

CREATE POLICY model_versions_insert ON model_versions
    FOR INSERT WITH CHECK (artist_id = auth.uid());

-- Export assets: scoped via project ownership
CREATE POLICY export_assets_select ON export_assets
    FOR SELECT USING (
        project_id IN (SELECT id FROM projects WHERE artist_id = auth.uid())
    );

CREATE POLICY export_assets_insert ON export_assets
    FOR INSERT WITH CHECK (
        project_id IN (SELECT id FROM projects WHERE artist_id = auth.uid())
    );

-- Audit log: read-only for authenticated users (their own events only)
CREATE POLICY audit_log_select ON audit_log
    FOR SELECT USING (actor = auth.uid()::text);

-- Audit log: insert by service role only (handled by server, not client)
-- No INSERT policy for regular users — inserts happen via service role
