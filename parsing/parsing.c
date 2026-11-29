/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   parsing.c                                          :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: tisilva <tisilva@student.42lisboa.com>     +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/27 08:17:46 by tisilva           #+#    #+#             */
/*   Updated: 2026/11/27 08:52:40 by tisilva          ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "push_swap.h"

static	int	check_stack(char *token, t_stack **stack_a)
{
	int		number;
	t_stack	*new;

	if (a_to_i(token, &number))
		return (1);
	new = new_stack(number);
	if (!new)
		return (1);
	add_bottom(stack_a, new);
	return (0);
}

static	int	check_flags(char *token, t_options *op)
{
	t_algorithm	method;

	if (!ft_strcmp(token, "--bench"))
	{
		if (op->bench)
			return (1);
		op->bench = 1;
		return (0);
	}
	method = is_flag(token);
	if (method == NONE)
		return (1);
	if (op->flag != NONE)
		return (1);
	op->flag = method;
	return (0);
}

static int	validation(char **tokens, t_data *data)
{
	int	i;

	i = 0;
	while (tokens[i])
	{
		if (is_number(tokens[i]))
		{
			if (check_stack(tokens[i], &data->a))
				return (1);
		}
		else if (check_flags(tokens[i], &data->options))
			return (1);
		i++;
	}
	return (INVALID);
}

int	parse_args(int argc, char **argv, t_data *data)
{
	char	**splits;
	int		i;
	int		count;

	i = 1;
	while (i < argc)
	{
		splits = split(argv[i]);
		if (!splits)
			return (1);
		count = count_words(argv[i]);
		if (!count || validation(splits, data))
			return (free_tokens(splits, count), 1);
		free_tokens(splits, count);
		i++;
	}
	return (!data->a || is_dup(data->a));
}
