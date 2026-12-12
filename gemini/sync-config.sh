#!/bin/bash

# Gemini/Antigravity Configuration Sync Script
# This script verifies and updates Gemini and Antigravity JSON configurations
# using jq for safe JSON manipulation (not text replacement)

set -euo pipefail

# Color output for readability
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GEMINI_HOME="${HOME}/.gemini/config"
CONFIG_FILE="${DOTFILES_DIR}/config.json"
MCP_CONFIG_FILE="${DOTFILES_DIR}/mcp_config.json"
TARGET_CONFIG="${GEMINI_HOME}/config.json"
TARGET_MCP_CONFIG="${GEMINI_HOME}/mcp_config.json"

# Logging functions
log_info() {
	echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
	echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warn() {
	echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
	echo -e "${RED}[ERROR]${NC} $1"
}

# Verify that jq is installed
check_jq() {
	if ! command -v jq &> /dev/null; then
		log_error "jq is not installed. Please install jq to continue."
		exit 1
	fi
	log_success "jq is available"
}

# Verify source files exist
verify_source_files() {
	log_info "Verifying source configuration files..."
	
	if [[ ! -f "$CONFIG_FILE" ]]; then
		log_error "Source config not found: $CONFIG_FILE"
		return 1
	fi
	
	if [[ ! -f "$MCP_CONFIG_FILE" ]]; then
		log_error "Source MCP config not found: $MCP_CONFIG_FILE"
		return 1
	fi
	
	log_success "Source files found"
	return 0
}

# Validate JSON file syntax
validate_json() {
	local file="$1"
	local name="$2"
	
	if ! jq empty "$file" 2>/dev/null; then
		log_error "Invalid JSON in $name: $file"
		return 1
	fi
	return 0
}

# Create target directory if it doesn't exist
ensure_target_dir() {
	if [[ ! -d "$GEMINI_HOME" ]]; then
		log_info "Creating target directory: $GEMINI_HOME"
		mkdir -p "$GEMINI_HOME"
		log_success "Directory created"
	fi
}

# Backup existing configuration files
backup_configs() {
	log_info "Creating backups of existing configuration files..."

	if [[ -f "$TARGET_CONFIG" ]]; then
		cp "$TARGET_CONFIG" "${TARGET_CONFIG}.BACKUP"
		log_success "Backed up config.json to ${TARGET_CONFIG}.BACKUP"
	fi

	if [[ -f "$TARGET_MCP_CONFIG" ]]; then
		cp "$TARGET_MCP_CONFIG" "${TARGET_MCP_CONFIG}.BACKUP"
		log_success "Backed up mcp_config.json to ${TARGET_MCP_CONFIG}.BACKUP"
	fi
}

# Verify target files exist and are valid JSON
verify_target_files() {
	log_info "Verifying target configuration files..."
	
	if [[ ! -f "$TARGET_CONFIG" ]]; then
		log_warn "Target config not found: $TARGET_CONFIG (will be created)"
		return 2
	fi
	
	if [[ ! -f "$TARGET_MCP_CONFIG" ]]; then
		log_warn "Target MCP config not found: $TARGET_MCP_CONFIG (will be created)"
		return 2
	fi
	
	if ! validate_json "$TARGET_CONFIG" "target config.json"; then
		return 1
	fi
	
	if ! validate_json "$TARGET_MCP_CONFIG" "target mcp_config.json"; then
		return 1
	fi
	
	log_success "Target files found and valid"
	return 0
}

# Compare two JSON objects at a specific path
compare_json_path() {
	local source_file="$1"
	local target_file="$2"
	local path="$3"
	local name="$4"
	
	local source_value target_value
	
	source_value=$(jq -r "getpath([$(echo "$path" | sed 's/\./,/g' | sed 's/^,//')])" "$source_file" 2>/dev/null || echo "null")
	target_value=$(jq -r "getpath([$(echo "$path" | sed 's/\./,/g' | sed 's/^,//')])" "$target_file" 2>/dev/null || echo "null")
	
	if [[ "$source_value" == "$target_value" ]]; then
		log_success "$name matches"
		return 0
	else
		log_warn "$name differs between source and target"
		return 1
	fi
}

# Merge JSON objects using jq
# This performs a deep merge of the source into the target
merge_json() {
	local source_file="$1"
	local target_file="$2"
	local output_file="$3"
	local name="$4"
	
	log_info "Merging $name from source to target..."
	
	if [[ ! -f "$target_file" ]]; then
		log_info "Target file doesn't exist, copying source..."
		cp "$source_file" "$output_file"
		log_success "File copied"
		return 0
	fi
	
	# Perform deep merge: source values override target values
	# We use the * operator for recursive merge
	if jq -s '.[0] * .[1]' "$target_file" "$source_file" > "${output_file}.tmp"; then
		mv "${output_file}.tmp" "$output_file"
		log_success "Merged successfully"
		return 0
	else
		log_error "Failed to merge $name"
		rm -f "${output_file}.tmp"
		return 1
	fi
}

# Verify specific fields in config.json
verify_config_fields() {
	log_info "Verifying config.json fields..."
	
	local source_file="$CONFIG_FILE"
	local target_file="$TARGET_CONFIG"
	
	# Check if plugins.swarm.enabled exists in both
	local source_plugins target_plugins
	source_plugins=$(jq '.plugins' "$source_file" 2>/dev/null)
	target_plugins=$(jq '.plugins' "$target_file" 2>/dev/null)
	
	if [[ "$source_plugins" == "$target_plugins" ]]; then
		log_success "plugins section matches"
	else
		log_warn "plugins section differs"
		log_info "Source plugins: $source_plugins"
		log_info "Target plugins: $target_plugins"
	fi
	
	# Extract specific critical fields
	local source_perms target_perms
	source_perms=$(jq '.userSettings.globalPermissionGrants.allow' "$source_file" 2>/dev/null | jq -S .)
	target_perms=$(jq '.userSettings.globalPermissionGrants.allow // []' "$target_file" 2>/dev/null | jq -S .)
	
	if [[ "$source_perms" == "$target_perms" ]]; then
		log_success "globalPermissionGrants.allow matches"
	else
		log_warn "globalPermissionGrants.allow differs"
	fi
}

# Verify specific fields in mcp_config.json
verify_mcp_config_fields() {
	log_info "Verifying mcp_config.json fields..."
	
	local source_file="$MCP_CONFIG_FILE"
	local target_file="$TARGET_MCP_CONFIG"
	
	local source_servers target_servers
	source_servers=$(jq '.mcpServers' "$source_file" 2>/dev/null)
	target_servers=$(jq '.mcpServers // {}' "$target_file" 2>/dev/null)
	
	if [[ "$source_servers" == "$target_servers" ]]; then
		log_success "mcpServers section matches"
	else
		log_warn "mcpServers section differs"
		log_info "Source servers: $source_servers"
		log_info "Target servers: $target_servers"
	fi
}

# Update config.json with safe jq merge
update_config() {
	log_info "Updating config.json with deep merge..."
	
	if [[ ! -f "$TARGET_CONFIG" ]]; then
		log_info "Creating new config.json..."
		cp "$CONFIG_FILE" "$TARGET_CONFIG"
		log_success "config.json created"
		return 0
	fi
	
	# Deep merge: target as base, source values override
	if jq -s '.[0] * .[1]' "$TARGET_CONFIG" "$CONFIG_FILE" > "${TARGET_CONFIG}.tmp"; then
		mv "${TARGET_CONFIG}.tmp" "$TARGET_CONFIG"
		log_success "config.json updated with jq merge"
		return 0
	else
		log_error "Failed to update config.json"
		rm -f "${TARGET_CONFIG}.tmp"
		return 1
	fi
}

# Update mcp_config.json with safe jq merge
update_mcp_config() {
	log_info "Updating mcp_config.json with deep merge..."
	
	if [[ ! -f "$TARGET_MCP_CONFIG" ]]; then
		log_info "Creating new mcp_config.json..."
		cp "$MCP_CONFIG_FILE" "$TARGET_MCP_CONFIG"
		log_success "mcp_config.json created"
		return 0
	fi
	
	# Deep merge: target as base, source values override
	if jq -s '.[0] * .[1]' "$TARGET_MCP_CONFIG" "$MCP_CONFIG_FILE" > "${TARGET_MCP_CONFIG}.tmp"; then
		mv "${TARGET_MCP_CONFIG}.tmp" "$TARGET_MCP_CONFIG"
		log_success "mcp_config.json updated with jq merge"
		return 0
	else
		log_error "Failed to update mcp_config.json"
		rm -f "${TARGET_MCP_CONFIG}.tmp"
		return 1
	fi
}

# Main function
main() {
	echo -e "${BLUE}╔════════════════════════════════════════════════════════════╗${NC}"
	echo -e "${BLUE}║  Gemini/Antigravity Configuration Sync                     ║${NC}"
	echo -e "${BLUE}╚════════════════════════════════════════════════════════════╝${NC}"
	echo ""
	
	check_jq
	verify_source_files || exit 1
	ensure_target_dir
	backup_configs

	# Validate all JSON files
	log_info "Validating JSON syntax..."
	validate_json "$CONFIG_FILE" "source config.json" || exit 1
	validate_json "$MCP_CONFIG_FILE" "source mcp_config.json" || exit 1
	
	# Check if target files exist
	verify_target_files
	local target_status=$?
	
	echo ""
	log_info "Starting verification and sync process..."
	echo ""
	
	# Verify target files if they exist
	if [[ $target_status -eq 0 ]]; then
		verify_config_fields
		verify_mcp_config_fields
		echo ""
	fi
	
	# Update configuration files using jq merge
	echo ""
	log_info "Syncing configuration files..."
	update_config || exit 1
	update_mcp_config || exit 1
	
	echo ""
	echo -e "${GREEN}╔════════════════════════════════════════════════════════════╗${NC}"
	echo -e "${GREEN}║  Configuration sync completed successfully!                ║${NC}"
	echo -e "${GREEN}╚════════════════════════════════════════════════════════════╝${NC}"
	echo ""
	echo "Configuration files:"
	echo "  • Source config: $CONFIG_FILE"
	echo "  • Target config: $TARGET_CONFIG"
	echo "  • Source MCP config: $MCP_CONFIG_FILE"
	echo "  • Target MCP config: $TARGET_MCP_CONFIG"
	echo ""
}

# Run main function
main "$@"
